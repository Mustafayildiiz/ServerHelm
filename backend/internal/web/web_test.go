package web_test

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"html"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"reflect"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/clock"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/web"
)

const (
	code       = "K7F2-9QXM-ABCD"
	resetToken = "test-reset-token"
	certA      = "00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF"
	certB      = "FF:EE:DD:CC:BB:AA:99:88:77:66:55:44:33:22:11:00:FF:EE:DD:CC:BB:AA:99:88:77:66:55:44:33:22:11:00"
)

var (
	styleElement = regexp.MustCompile(`(?s)<style>(.*)</style>`)
	linkTarget   = regexp.MustCompile(`<a href="([^"]*)">Uygulamada aç</a>`)
	codeElement  = regexp.MustCompile(`(?s)<code>(.*)</code>`)
)

func testConfig() web.Config {
	return web.Config{PublicBaseURL: "https://serverhelm.test/", AndroidPackage: "com.serverhelm.app", AndroidCertSHA256: certA}
}

// newServer returns the pages behind the same middleware as in cmd/server, and the
// log it writes.
func newServer(t *testing.T, cfg web.Config) (http.Handler, *bytes.Buffer) {
	t.Helper()
	pages, err := web.New(cfg)
	if err != nil {
		t.Fatal(err)
	}
	mux := http.NewServeMux()
	pages.Register(mux)
	logs := &bytes.Buffer{}
	logger := slog.New(slog.NewJSONHandler(logs, nil))
	clk := clock.NewFake(time.Date(2026, 1, 31, 12, 0, 0, 0, time.UTC))
	return httpx.RequestID(httpx.AccessLog(logger, clk, false)(httpx.Recover(logger)(mux))), logs
}

func get(t *testing.T, h http.Handler, path string) *httptest.ResponseRecorder {
	t.Helper()
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequestWithContext(t.Context(), http.MethodGet, path, nil))
	return rec
}

// find returns the unescaped first group of pattern, which must match once.
func find(t *testing.T, pattern *regexp.Regexp, body string) string {
	t.Helper()
	found := pattern.FindAllStringSubmatch(body, -1)
	if len(found) != 1 {
		t.Fatalf("%s matches %d times in %s", pattern, len(found), body)
	}
	return html.UnescapeString(found[0][1])
}

func TestPages(t *testing.T) {
	t.Parallel()
	server, _ := newServer(t, testConfig())
	for _, tt := range []struct {
		path, link string
		texts      []string
	}{
		{"/davet/" + code, "intent://serverhelm.test/davet/" + code + "#Intent;scheme=https;package=com.serverhelm.app;end", []string{
			"<title>ServerHelm daveti</title>", "<h1>ServerHelm daveti</h1>",
			"<p>Bir sunucuya davet edildin. Daveti uygulamada açıp onayla.</p>",
			"<p>Açılmazsa uygulamada Sunucular > + > Davet koduyla katıl'ı seç ve bu kodu gir:</p>\n<code>" + code + "</code>",
		}},
		{"/sifirla/" + resetToken, "intent://serverhelm.test/sifirla/" + resetToken + "#Intent;scheme=https;package=com.serverhelm.app;end", []string{
			"<title>Parolanı sıfırla</title>", "<h1>Parolanı sıfırla</h1>",
			"<p>Bu bağlantı ServerHelm uygulamasında açılır. Bağlantıyı uygulamanın kurulu olduğu telefonda aç.</p>",
		}},
	} {
		rec := get(t, server, tt.path)
		body := rec.Body.String()
		if rec.Code != 200 {
			t.Fatalf("%s = %d", tt.path, rec.Code)
		}
		for _, text := range tt.texts {
			if !strings.Contains(html.UnescapeString(body), text) {
				t.Errorf("%s does not say %q:\n%s", tt.path, text, body)
			}
		}
		if got := find(t, linkTarget, body); got != tt.link {
			t.Errorf("%s links to %q, want %q", tt.path, got, tt.link)
		}

		style := styleElement.FindStringSubmatch(body)
		if style == nil {
			t.Fatalf("%s has no style", tt.path)
		}
		sum := sha256.Sum256([]byte(style[1]))
		want := http.Header{
			"Content-Type":    {"text/html; charset=utf-8"},
			"Cache-Control":   {"no-store"},
			"Referrer-Policy": {"no-referrer"},
			"Content-Security-Policy": {"default-src 'none'; style-src 'sha256-" + base64.StdEncoding.EncodeToString(sum[:]) +
				"'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"},
			"X-Content-Type-Options": {"nosniff"},
		}
		got := rec.Header().Clone()
		got.Del("X-Request-Id")
		if !reflect.DeepEqual(got, want) { // no cookie either
			t.Errorf("%s headers = %v, want %v", tt.path, got, want)
		}
		if !strings.Contains(body, `<meta name="robots" content="noindex">`) || !strings.Contains(style[1], "prefers-color-scheme: dark") {
			t.Errorf("%s may be indexed or has no dark theme", tt.path)
		}
		for _, banned := range []string{"<script", "<form", "<input", "<link", "<img", "style=", "src=", "url(", "@import", "http://", "https://"} {
			if strings.Contains(body, banned) {
				t.Errorf("%s contains %s", tt.path, banned)
			}
		}
	}
}

// Anyone can write anything into a link. It must stay text, and it must not choose
// what the button opens.
func TestPagesEscapeTheirInput(t *testing.T) {
	t.Parallel()
	server, _ := newServer(t, testConfig())
	for _, page := range []string{"/davet/", "/sifirla/"} {
		tags := strings.Count(get(t, server, page+code).Body.String(), "<")
		for _, input := range []string{
			"<script>alert(1)</script>",
			`"><img src=x onerror=alert(1)>`,
			"'onmouseover='alert(1)",
			"</code></main><a href=//evil.test>",
			"&lt;script&gt;",
			"{{.Host}}",
			"javascript:alert(1)",
			"x#Intent;scheme=https;package=evil.app;S.browser_fallback_url=https%3A%2F%2Fevil.test;end",
			"x;end?a=b&c=d",
			"/../../evil.test/",
			"ışık %25 +",
		} {
			rec := get(t, server, page+url.PathEscape(input))
			body := rec.Body.String()
			if rec.Code != 200 || strings.Count(body, "<") != tags {
				t.Errorf("%s%s changes the page: %d %s", page, input, rec.Code, body)
				continue
			}
			if page == "/davet/" {
				if shown := find(t, codeElement, body); shown != input {
					t.Errorf("code %q is shown as %q", input, shown)
				}
			}
			link, err := url.Parse(find(t, linkTarget, body))
			if err != nil {
				t.Errorf("link for %q: %v", input, err)
				continue
			}
			want := url.URL{Scheme: "intent", Host: "serverhelm.test", Path: page + input, Fragment: "Intent;scheme=https;package=com.serverhelm.app;end"}
			if got := (url.URL{Scheme: link.Scheme, Host: link.Host, Path: link.Path, RawQuery: link.RawQuery, Fragment: link.Fragment}); got != want {
				t.Errorf("link for %q = %+v, want %+v", input, got, want)
			}
		}
	}
}

func TestPagesKeepSecretsOutOfTheLog(t *testing.T) {
	t.Parallel()
	server, logs := newServer(t, testConfig())
	for prefix, secret := range map[string]string{"/davet/": code, "/sifirla/": resetToken} {
		for _, tt := range []struct {
			method, path string
			status       int
		}{
			{"GET", prefix + secret, 200},
			{"HEAD", prefix + secret, 200},
			{"GET", prefix + secret + "?" + secret, 200},
			{"POST", prefix + secret, 405},
			{"GET", prefix + secret + "/", 404},
			{"GET", prefix + secret + "/" + secret, 404},
			{"GET", "/" + prefix + secret, 307},
			{"GET", prefix + "./" + secret, 307},
			{"GET", strings.ToUpper(prefix) + secret, 404},
		} {
			req := httptest.NewRequestWithContext(t.Context(), tt.method, "http://serverhelm.test"+tt.path, nil)
			rec := httptest.NewRecorder()
			server.ServeHTTP(rec, req)
			if rec.Code != tt.status {
				t.Errorf("%s %s = %d, want %d", tt.method, tt.path, rec.Code, tt.status)
			}
			if line := logs.String(); strings.Contains(line, secret) || !strings.Contains(line, `"route":`) {
				t.Errorf("%s %s was logged as %s", tt.method, tt.path, line)
			}
			logs.Reset()
		}
	}
	get(t, server, "/davet/"+code)
	get(t, server, "/sifirla/"+resetToken)
	for _, route := range []string{`"route":"GET /davet/{code}"`, `"route":"GET /sifirla/{token}"`} {
		if !strings.Contains(logs.String(), route) {
			t.Errorf("log has no %s: %s", route, logs)
		}
	}
}

func TestAssetLinks(t *testing.T) {
	t.Parallel()
	for _, tt := range []struct {
		certs string
		want  []string
	}{
		{certA, []string{certA}},
		{" " + certA + " , " + strings.ToLower(certB) + ",", []string{certA, certB}},
		{"", nil}, // development
	} {
		cfg := testConfig()
		cfg.AndroidCertSHA256 = tt.certs
		server, _ := newServer(t, cfg)
		rec := get(t, server, "/.well-known/assetlinks.json")
		if rec.Code != 200 || rec.Header().Get("Content-Type") != "application/json" {
			t.Errorf("%q: %d %v", tt.certs, rec.Code, rec.Header())
		}
		want := []any{}
		if tt.want != nil {
			certs := []any{}
			for _, cert := range tt.want {
				certs = append(certs, cert)
			}
			want = append(want, map[string]any{
				"relation": []any{"delegate_permission/common.handle_all_urls"},
				"target":   map[string]any{"namespace": "android_app", "package_name": "com.serverhelm.app", "sha256_cert_fingerprints": certs},
			})
		}
		var got []any
		if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil || !reflect.DeepEqual(got, want) {
			t.Errorf("%q: %s, want %v", tt.certs, rec.Body, want)
		}
	}
}

func TestNewRejectsBadSettings(t *testing.T) {
	t.Parallel()
	for name, change := range map[string]func(*web.Config){
		"no base URL":            func(c *web.Config) { c.PublicBaseURL = "" },
		"base URL without host":  func(c *web.Config) { c.PublicBaseURL = "serverhelm.test" },
		"fingerprint too short":  func(c *web.Config) { c.AndroidCertSHA256 = certA[:59] },
		"fingerprint not in hex": func(c *web.Config) { c.AndroidCertSHA256 = "ZZ" + certA[2:] },
		"one of two is wrong":    func(c *web.Config) { c.AndroidCertSHA256 = certA + "," + strings.ReplaceAll(certB, ":", "") },
	} {
		cfg := testConfig()
		change(&cfg)
		if _, err := web.New(cfg); err == nil {
			t.Errorf("%s was accepted", name)
		}
	}
}
