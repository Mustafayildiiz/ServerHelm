package push

import (
	"bytes"
	"context"
	"crypto/rsa"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
)

const (
	fcmBaseURL = "https://fcm.googleapis.com"
	fcmScope   = "https://www.googleapis.com/auth/firebase.messaging"
	// fcmChannel is the notification channel that the app creates.
	fcmChannel = "alerts"

	assertionLifetime = time.Hour
	// accessTokenMargin is how long before its end an access token is replaced.
	accessTokenMargin = 5 * time.Minute
	maxResponseBytes  = 64 << 10
)

// FCMConfig lists the settings of FCM.
type FCMConfig struct {
	// Credentials is the JSON key of a Firebase service account.
	Credentials []byte
	Clock       clock.Clock
	// BaseURL replaces the address of FCM in tests.
	BaseURL string
}

// FCM sends messages with the HTTP v1 API of Firebase Cloud Messaging.
type FCM struct {
	clk      clock.Clock
	client   *http.Client
	sendURL  string
	tokenURL string
	email    string
	keyID    string
	key      *rsa.PrivateKey

	mu          sync.Mutex
	accessToken string
	expiresAt   time.Time
}

// NewFCM reads the credentials. It does not connect yet.
func NewFCM(cfg FCMConfig) (*FCM, error) {
	var account struct {
		ProjectID    string `json:"project_id"`
		PrivateKeyID string `json:"private_key_id"`
		PrivateKey   string `json:"private_key"`
		ClientEmail  string `json:"client_email"`
		TokenURI     string `json:"token_uri"`
	}
	if err := json.Unmarshal(cfg.Credentials, &account); err != nil {
		return nil, errors.New("firebase credentials are not valid JSON") // the cause could quote them
	}
	if account.ProjectID == "" || account.ClientEmail == "" || account.TokenURI == "" {
		return nil, errors.New("firebase credentials need project_id, client_email and token_uri")
	}
	key, err := jwt.ParseRSAPrivateKeyFromPEM([]byte(account.PrivateKey))
	if err != nil {
		return nil, fmt.Errorf("read private_key of the firebase credentials: %w", err)
	}
	base := cfg.BaseURL
	if base == "" {
		base = fcmBaseURL
	}
	return &FCM{
		clk:      cfg.Clock,
		client:   &http.Client{Timeout: 10 * time.Second},
		sendURL:  base + "/v1/projects/" + url.PathEscape(account.ProjectID) + "/messages:send",
		tokenURL: account.TokenURI,
		email:    account.ClientEmail,
		keyID:    account.PrivateKeyID,
		key:      key,
	}, nil
}

// The message as docs/11-api-sozlesmesi.md describes it.
type (
	fcmRequest struct {
		Message fcmMessage `json:"message"`
	}
	fcmMessage struct {
		Token        string            `json:"token"`
		Notification fcmNotification   `json:"notification"`
		Data         map[string]string `json:"data"`
		Android      fcmAndroid        `json:"android"`
	}
	fcmNotification struct {
		Title string `json:"title"`
		Body  string `json:"body"`
	}
	fcmAndroid struct {
		Notification struct {
			ChannelID string `json:"channel_id"`
		} `json:"notification"`
	}
)

// Send implements Sender.
func (f *FCM) Send(ctx context.Context, deviceToken string, msg Message) error {
	accessToken, err := f.authorize(ctx)
	if err != nil {
		return err
	}
	message := fcmMessage{
		Token:        deviceToken,
		Notification: fcmNotification{Title: msg.Title, Body: msg.Body},
		Data:         map[string]string{"type": "alert", "alert_id": msg.AlertID.String(), "server_id": msg.ServerID.String()},
	}
	message.Android.Notification.ChannelID = fcmChannel
	body, err := json.Marshal(fcmRequest{Message: message})
	if err != nil {
		return fmt.Errorf("encode push: %w", err)
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, f.sendURL, bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("prepare push: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+accessToken)
	status, answer, err := f.do(req)
	if err != nil {
		return fmt.Errorf("send push: %w", err)
	}
	if status == http.StatusOK {
		return nil
	}
	if status == http.StatusUnauthorized {
		f.forget(accessToken)
	}
	return sendError(status, answer)
}

// sendError explains a refused message. It leaves out the text of the answer, which can
// contain the device token.
func sendError(status int, answer []byte) error {
	var body struct {
		Error struct {
			Status  string `json:"status"`
			Details []struct {
				ErrorCode string `json:"errorCode"`
			} `json:"details"`
		} `json:"error"`
	}
	_ = json.Unmarshal(answer, &body) // a proxy may answer with something else
	code := body.Error.Status
	for _, detail := range body.Error.Details {
		if detail.ErrorCode == "UNREGISTERED" {
			return ErrUnregistered
		}
		if detail.ErrorCode != "" {
			code = detail.ErrorCode
		}
	}
	return fmt.Errorf("send push: FCM answered %d %.40q", status, code)
}

// authorize returns an access token for the service account, see
// https://developers.google.com/identity/protocols/oauth2/service-account.
func (f *FCM) authorize(ctx context.Context) (string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	now := f.clk.Now()
	if f.accessToken != "" && now.Before(f.expiresAt.Add(-accessTokenMargin)) {
		return f.accessToken, nil
	}
	assertion := jwt.NewWithClaims(jwt.SigningMethodRS256, jwt.MapClaims{
		"iss": f.email, "scope": fcmScope, "aud": f.tokenURL, "iat": now.Unix(), "exp": now.Add(assertionLifetime).Unix(),
	})
	if f.keyID != "" {
		assertion.Header["kid"] = f.keyID
	}
	signed, err := assertion.SignedString(f.key)
	if err != nil {
		return "", fmt.Errorf("sign in to firebase: %w", err)
	}
	form := url.Values{"grant_type": {"urn:ietf:params:oauth:grant-type:jwt-bearer"}, "assertion": {signed}}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, f.tokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return "", fmt.Errorf("sign in to firebase: %w", err)
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	status, answer, err := f.do(req)
	if err != nil {
		return "", fmt.Errorf("sign in to firebase: %w", err)
	}
	var granted struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int64  `json:"expires_in"`
	}
	if status != http.StatusOK || json.Unmarshal(answer, &granted) != nil || granted.AccessToken == "" {
		return "", fmt.Errorf("sign in to firebase: no access token, status %d", status)
	}
	f.accessToken, f.expiresAt = granted.AccessToken, now.Add(time.Duration(granted.ExpiresIn)*time.Second)
	return f.accessToken, nil
}

// forget drops an access token that FCM refused, so that the next message gets a new one.
func (f *FCM) forget(accessToken string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.accessToken == accessToken {
		f.accessToken = ""
	}
}

func (f *FCM) do(req *http.Request) (status int, body []byte, err error) {
	res, err := f.client.Do(req)
	if err != nil {
		return 0, nil, err
	}
	defer func() { _ = res.Body.Close() }()
	body, err = io.ReadAll(io.LimitReader(res.Body, maxResponseBytes))
	if err != nil {
		return 0, nil, fmt.Errorf("read answer: %w", err)
	}
	return res.StatusCode, body, nil
}
