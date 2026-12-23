// Package web serves the public pages behind the links in invites and password reset
// mails, and the file that lets the Android app open those links itself.
package web

import (
	"bytes"
	"crypto/sha256"
	"embed"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"html/template"
	"net/http"
	"net/url"
	"regexp"
	"strings"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
)

var (
	//go:embed templates/*.html
	templateFS embed.FS
	//go:embed templates/style.css
	style string

	inviteTemplate = template.Must(template.ParseFS(templateFS, "templates/layout.html", "templates/invite.html"))
	resetTemplate  = template.Must(template.ParseFS(templateFS, "templates/layout.html", "templates/reset.html"))

	// securityPolicy allows the page's own style and nothing else: no script, no
	// resource, no form and no frame around it.
	securityPolicy = "default-src 'none'; style-src '" + sourceHash(style) + "'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"

	fingerprintPattern = regexp.MustCompile(`^([0-9A-F]{2}:){31}[0-9A-F]{2}$`)
)

func sourceHash(source string) string {
	sum := sha256.Sum256([]byte(source))
	return "sha256-" + base64.StdEncoding.EncodeToString(sum[:])
}

// Config holds the settings of the pages, see docs/12-kurulum-ve-yayin.md.
type Config struct {
	PublicBaseURL     string
	AndroidPackage    string
	AndroidCertSHA256 string // comma separated
}

// Pages serves the link pages. They never look anything up: a page neither knows
// nor says whether its code or token is valid.
type Pages struct {
	host           string
	androidPackage string
	assetLinks     []byte
}

// New validates cfg and returns the pages.
func New(cfg Config) (*Pages, error) {
	base, err := url.Parse(cfg.PublicBaseURL)
	if err != nil || base.Host == "" {
		return nil, errors.New("PUBLIC_BASE_URL must be an absolute URL")
	}
	links, err := assetLinks(cfg.AndroidPackage, cfg.AndroidCertSHA256)
	if err != nil {
		return nil, err
	}
	return &Pages{host: base.Host, androidPackage: cfg.AndroidPackage, assetLinks: links}, nil
}

// Register adds the pages to mux. A pattern that ends in a slash must not be added
// for them: the mux would then log the path itself, with the code in it.
func (p *Pages) Register(mux *http.ServeMux) {
	mux.HandleFunc("GET /davet/{code}", func(w http.ResponseWriter, r *http.Request) {
		p.render(w, r, inviteTemplate, r.PathValue("code"))
	})
	mux.HandleFunc("GET /sifirla/{token}", func(w http.ResponseWriter, r *http.Request) {
		p.render(w, r, resetTemplate, r.PathValue("token"))
	})
	mux.HandleFunc("GET /.well-known/assetlinks.json", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write(p.assetLinks)
	})
}

func (p *Pages) render(w http.ResponseWriter, r *http.Request, page *template.Template, secret string) {
	var body bytes.Buffer
	err := page.ExecuteTemplate(&body, "layout.html", struct {
		Style                       template.CSS
		Host, Package, Secret, Path string
	}{
		Style: template.CSS(style), Host: p.host, Package: p.androidPackage, Secret: secret,
		// html/template would keep "#" and ";" in a path, and with them a crafted code
		// could choose which app the intent link opens.
		Path: url.PathEscape(secret),
	})
	if err != nil {
		httpx.WriteError(w, r, fmt.Errorf("render page: %w", err))
		return
	}
	h := w.Header()
	h.Set("Content-Type", "text/html; charset=utf-8")
	h.Set("Content-Security-Policy", securityPolicy)
	h.Set("Referrer-Policy", "no-referrer")
	h.Set("Cache-Control", "no-store")
	h.Set("X-Content-Type-Options", "nosniff")
	_, _ = w.Write(body.Bytes())
}

// assetLinks returns the statement that ties the domain to the Android app. Without
// a fingerprint there is no app to name and the list is empty.
func assetLinks(androidPackage, fingerprints string) ([]byte, error) {
	type target struct {
		Namespace    string   `json:"namespace"`
		PackageName  string   `json:"package_name"`
		Fingerprints []string `json:"sha256_cert_fingerprints"`
	}
	type statement struct {
		Relation []string `json:"relation"`
		Target   target   `json:"target"`
	}

	var certs []string
	for _, raw := range strings.Split(fingerprints, ",") {
		cert := strings.ToUpper(strings.TrimSpace(raw))
		if cert == "" {
			continue
		}
		if !fingerprintPattern.MatchString(cert) {
			return nil, errors.New("ANDROID_CERT_SHA256 must list SHA-256 fingerprints like AB:CD:… (32 bytes)")
		}
		certs = append(certs, cert)
	}
	statements := []statement{}
	if len(certs) > 0 {
		statements = append(statements, statement{
			Relation: []string{"delegate_permission/common.handle_all_urls"},
			Target:   target{Namespace: "android_app", PackageName: androidPackage, Fingerprints: certs},
		})
	}
	links, err := json.Marshal(statements)
	if err != nil {
		return nil, fmt.Errorf("encode asset links: %w", err)
	}
	return links, nil
}
