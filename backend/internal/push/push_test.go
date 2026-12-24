package push_test

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
)

const (
	testDevice  = "test-device"
	testAccount = "push@serverhelm.test"
)

var testMessage = push.Message{
	Title: "CPU %92", Body: "Ev Sunucusu · son 5 dakikadır %90 üzerinde",
	AlertID: uuid.MustParse("00000000-0000-0000-0000-000000000001"), ServerID: uuid.MustParse("00000000-0000-0000-0000-000000000002"),
}

// firebase plays Google's token endpoint and FCM.
type firebase struct {
	t           *testing.T
	clk         *clock.Fake
	key         *rsa.PrivateKey
	url         string
	signIns     int
	tokenStatus int
	// status and answer are what FCM says to a message.
	status   int
	answer   string
	messages []map[string]any
}

func newFirebase(t *testing.T) (*firebase, *push.FCM) {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	f := &firebase{
		t: t, clk: clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC)), key: key,
		tokenStatus: http.StatusOK, status: http.StatusOK, answer: `{"name":"projects/test-project/messages/1"}`,
	}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /token", f.signIn)
	mux.HandleFunc("POST /v1/projects/test-project/messages:send", f.send)
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	f.url = srv.URL
	client, err := push.NewFCM(push.FCMConfig{Credentials: f.credentials(nil), Clock: f.clk, BaseURL: srv.URL})
	if err != nil {
		t.Fatal(err)
	}
	return f, client
}

// credentials returns the key file of the service account, with some fields changed.
func (f *firebase) credentials(changes map[string]string) []byte {
	f.t.Helper()
	der, err := x509.MarshalPKCS8PrivateKey(f.key)
	if err != nil {
		f.t.Fatal(err)
	}
	account := map[string]string{
		"project_id": "test-project", "private_key_id": "test-key", "client_email": testAccount, "token_uri": f.url + "/token",
		"private_key": string(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der})),
	}
	for name, value := range changes {
		account[name] = value
	}
	raw, err := json.Marshal(account)
	if err != nil {
		f.t.Fatal(err)
	}
	return raw
}

func (f *firebase) signIn(w http.ResponseWriter, r *http.Request) {
	f.signIns++
	if got := r.PostFormValue("grant_type"); got != "urn:ietf:params:oauth:grant-type:jwt-bearer" {
		f.t.Errorf("grant_type = %q", got)
	}
	claims := jwt.MapClaims{}
	assertion, err := jwt.ParseWithClaims(r.PostFormValue("assertion"), claims, func(*jwt.Token) (any, error) { return &f.key.PublicKey, nil },
		jwt.WithValidMethods([]string{"RS256"}), jwt.WithTimeFunc(f.clk.Now), jwt.WithAudience(f.url+"/token"), jwt.WithIssuer(testAccount))
	if err != nil {
		f.t.Errorf("assertion: %v", err)
		return
	}
	issued, expires := float64(f.clk.Now().Unix()), float64(f.clk.Now().Add(time.Hour).Unix())
	if claims["scope"] != "https://www.googleapis.com/auth/firebase.messaging" || claims["iat"] != issued || claims["exp"] != expires || assertion.Header["kid"] != "test-key" {
		f.t.Errorf("claims = %v, header = %v", claims, assertion.Header)
	}
	w.WriteHeader(f.tokenStatus)
	_ = json.NewEncoder(w).Encode(map[string]any{"access_token": "test-access", "expires_in": 3600, "token_type": "Bearer"})
}

func (f *firebase) send(w http.ResponseWriter, r *http.Request) {
	if got := r.Header.Get("Authorization"); got != "Bearer test-access" {
		f.t.Errorf("Authorization = %q", got)
	}
	var body map[string]any
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		f.t.Error(err)
	}
	f.messages = append(f.messages, body)
	w.WriteHeader(f.status)
	_, _ = io.WriteString(w, f.answer)
}

func TestFCMMessage(t *testing.T) {
	t.Parallel()
	f, client := newFirebase(t)
	if err := client.Send(t.Context(), testDevice, testMessage); err != nil {
		t.Fatal(err)
	}
	want := []map[string]any{{"message": map[string]any{
		"token":        testDevice,
		"notification": map[string]any{"title": testMessage.Title, "body": testMessage.Body},
		"data":         map[string]any{"type": "alert", "alert_id": testMessage.AlertID.String(), "server_id": testMessage.ServerID.String()},
		"android":      map[string]any{"notification": map[string]any{"channel_id": "alerts"}},
	}}}
	if !reflect.DeepEqual(f.messages, want) {
		t.Errorf("messages =\n%v, want\n%v", f.messages, want)
	}

	// One sign-in lasts until shortly before its hour is over.
	f.clk.Advance(54 * time.Minute)
	if err := client.Send(t.Context(), testDevice, testMessage); err != nil || f.signIns != 1 {
		t.Errorf("err = %v after %d sign-ins, want 1", err, f.signIns)
	}
	f.clk.Advance(time.Minute)
	if err := client.Send(t.Context(), testDevice, testMessage); err != nil || f.signIns != 2 {
		t.Errorf("err = %v after %d sign-ins, want 2", err, f.signIns)
	}
}

func TestFCMErrors(t *testing.T) {
	t.Parallel()
	fcmError := func(status, code string) string {
		return `{"error":{"status":"` + status + `","message":"about ` + testDevice + `","details":[` +
			`{"@type":"type.googleapis.com/google.rpc.BadRequest"},{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"` + code + `"}]}}`
	}
	for name, c := range map[string]struct {
		status       int
		answer       string
		unregistered bool
		text         string
	}{
		"app removed": {404, fcmError("NOT_FOUND", "UNREGISTERED"), true, "not registered"},
		// Everybody would lose their pushes if this counted as a dead device.
		"unknown project": {404, `{"error":{"status":"NOT_FOUND"}}`, false, "404 \"NOT_FOUND\""},
		"bad token":       {400, fcmError("INVALID_ARGUMENT", "INVALID_ARGUMENT"), false, "400 \"INVALID_ARGUMENT\""},
		"overloaded":      {503, fcmError("UNAVAILABLE", "UNAVAILABLE"), false, "503 \"UNAVAILABLE\""},
		"proxy":           {502, "<html>" + testDevice + "</html>", false, "502"},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			f, client := newFirebase(t)
			f.status, f.answer = c.status, c.answer
			err := client.Send(t.Context(), testDevice, testMessage)
			if err == nil || errors.Is(err, push.ErrUnregistered) != c.unregistered || !strings.Contains(err.Error(), c.text) {
				t.Errorf("err = %v", err)
			} else if strings.Contains(err.Error(), testDevice) || strings.Contains(err.Error(), "test-access") {
				t.Errorf("the error contains a secret: %v", err)
			}
		})
	}

	t.Run("refused access token", func(t *testing.T) {
		t.Parallel()
		f, client := newFirebase(t)
		f.status = http.StatusUnauthorized
		if err := client.Send(t.Context(), testDevice, testMessage); err == nil {
			t.Error("no error")
		}
		f.status = http.StatusOK
		if err := client.Send(t.Context(), testDevice, testMessage); err != nil || f.signIns != 2 {
			t.Errorf("err = %v after %d sign-ins, want a new one", err, f.signIns)
		}
	})
	t.Run("refused sign-in", func(t *testing.T) {
		t.Parallel()
		f, client := newFirebase(t)
		f.tokenStatus = http.StatusForbidden
		if err := client.Send(t.Context(), testDevice, testMessage); err == nil || strings.Contains(err.Error(), "test-access") || len(f.messages) != 0 {
			t.Errorf("err = %v after %d messages", err, len(f.messages))
		}
	})
	t.Run("ended context", func(t *testing.T) {
		t.Parallel()
		_, client := newFirebase(t)
		ctx, cancel := context.WithCancel(t.Context())
		cancel()
		if err := client.Send(ctx, testDevice, testMessage); !errors.Is(err, context.Canceled) {
			t.Errorf("err = %v", err)
		}
	})
}

func TestFCMCredentials(t *testing.T) {
	t.Parallel()
	f, _ := newFirebase(t)
	const secret = "not-a-real-key"
	for name, credentials := range map[string][]byte{
		"empty":      nil,
		"no JSON":    []byte(secret),
		"no project": f.credentials(map[string]string{"project_id": ""}),
		"no account": f.credentials(map[string]string{"client_email": ""}),
		"no address": f.credentials(map[string]string{"token_uri": ""}),
		"bad key":    f.credentials(map[string]string{"private_key": secret}),
	} {
		if _, err := push.NewFCM(push.FCMConfig{Credentials: credentials, Clock: f.clk}); err == nil || strings.Contains(err.Error(), secret) {
			t.Errorf("%s: err = %v", name, err)
		}
	}
}

func TestLogSender(t *testing.T) {
	t.Parallel()
	var logs bytes.Buffer
	if err := push.NewLogSender(slog.New(slog.NewJSONHandler(&logs, nil))).Send(t.Context(), testDevice, testMessage); err != nil {
		t.Fatal(err)
	}
	for _, text := range []string{testMessage.Title, testMessage.Body, testMessage.AlertID.String(), testMessage.ServerID.String()} {
		if !strings.Contains(logs.String(), text) {
			t.Errorf("%q is not in the log: %s", text, logs.String())
		}
	}
	if strings.Contains(logs.String(), testDevice) {
		t.Error("the device token is in the log")
	}
}
