package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

var allKeys = []string{
	"APP_ENV", "HTTP_ADDR", "DATABASE_URL", "POSTGRES_PASSWORD", "PUBLIC_BASE_URL",
	"JWT_SECRET", "TOKEN_PEPPER", "SMTP_HOST", "SMTP_PORT", "SMTP_USERNAME",
	"SMTP_PASSWORD", "SMTP_FROM", "PUSH_MODE", "FCM_CREDENTIALS_FILE",
	"ANDROID_PACKAGE", "ANDROID_CERT_SHA256", "TRUST_CF_HEADERS", "TUNNEL_TOKEN",
	"OFFLINE_AFTER", "COMMAND_TTL", "COMMAND_EXEC_TIMEOUT", "ACCESS_TOKEN_TTL",
	"REFRESH_TOKEN_TTL",
}

// clearEnv unsets every known key for the duration of the test.
func clearEnv(t *testing.T) {
	t.Helper()
	for _, k := range allKeys {
		if old, ok := os.LookupEnv(k); ok {
			t.Cleanup(func() { _ = os.Setenv(k, old) })
		} else {
			t.Cleanup(func() { _ = os.Unsetenv(k) })
		}
		_ = os.Unsetenv(k)
	}
}

func chdir(t *testing.T, dir string) {
	t.Helper()
	old, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Chdir(dir); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chdir(old) })
}

func TestLoadDefaults(t *testing.T) {
	clearEnv(t)
	chdir(t, t.TempDir())
	t.Setenv("DATABASE_URL", "postgres://x")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.AppEnv != "development" || cfg.HTTPAddr != ":8080" || cfg.PushMode != "log" {
		t.Errorf("unexpected defaults: %+v", cfg)
	}
	if cfg.OfflineAfter != 90*time.Second || cfg.CommandTTL != 5*time.Minute ||
		cfg.CommandExecTimeout != 120*time.Second || cfg.AccessTokenTTL != 15*time.Minute ||
		cfg.RefreshTokenTTL != 30*24*time.Hour {
		t.Errorf("unexpected duration defaults: %+v", cfg)
	}
	if cfg.SMTPPort != 1025 || cfg.AndroidPackage != "com.serverhelm.app" || cfg.TrustCFHeaders {
		t.Errorf("unexpected defaults: %+v", cfg)
	}
}

func TestLoadDotEnvUpwardAndEnvPrecedence(t *testing.T) {
	clearEnv(t)
	root := t.TempDir()
	env := "# comment\nDATABASE_URL=postgres://from-file\nexport HTTP_ADDR=\":9090\"\nSMTP_FROM='A <a@b.test>'\n"
	if err := os.WriteFile(filepath.Join(root, ".env"), []byte(env), 0o600); err != nil {
		t.Fatal(err)
	}
	nested := filepath.Join(root, "a", "b")
	if err := os.MkdirAll(nested, 0o755); err != nil {
		t.Fatal(err)
	}
	chdir(t, nested)
	t.Setenv("HTTP_ADDR", ":7070") // process env wins over file

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.DatabaseURL != "postgres://from-file" {
		t.Errorf("DatabaseURL = %q", cfg.DatabaseURL)
	}
	if cfg.HTTPAddr != ":7070" {
		t.Errorf("HTTPAddr = %q, want env to override file", cfg.HTTPAddr)
	}
	if cfg.SMTPFrom != "A <a@b.test>" {
		t.Errorf("SMTPFrom = %q", cfg.SMTPFrom)
	}
}

func TestLoadRequiresDatabaseURL(t *testing.T) {
	clearEnv(t)
	chdir(t, t.TempDir())
	if _, err := Load(); err == nil || !strings.Contains(err.Error(), "DATABASE_URL") {
		t.Fatalf("expected DATABASE_URL error, got %v", err)
	}
}

func TestLoadInvalidDuration(t *testing.T) {
	clearEnv(t)
	chdir(t, t.TempDir())
	t.Setenv("DATABASE_URL", "postgres://x")
	t.Setenv("OFFLINE_AFTER", "soon")
	if _, err := Load(); err == nil || !strings.Contains(err.Error(), "OFFLINE_AFTER") {
		t.Fatalf("expected OFFLINE_AFTER error, got %v", err)
	}
}

func setProduction(t *testing.T) {
	t.Helper()
	clearEnv(t)
	chdir(t, t.TempDir())
	t.Setenv("APP_ENV", "production")
	t.Setenv("DATABASE_URL", "postgres://x")
	t.Setenv("PUBLIC_BASE_URL", "https://example.test")
	t.Setenv("JWT_SECRET", strings.Repeat("j", 32))
	t.Setenv("TOKEN_PEPPER", strings.Repeat("p", 32))
	t.Setenv("SMTP_HOST", "smtp.example.test")
	t.Setenv("SMTP_FROM", "ServerHelm <no-reply@example.test>")
	t.Setenv("ANDROID_CERT_SHA256", "00:11")
}

func TestProductionValid(t *testing.T) {
	setProduction(t)
	if _, err := Load(); err != nil {
		t.Fatalf("Load: %v", err)
	}
}

func TestProductionValidation(t *testing.T) {
	tests := []struct {
		name string
		set  func(t *testing.T)
		want string
	}{
		{"missing base url", func(t *testing.T) { t.Setenv("PUBLIC_BASE_URL", "") }, "PUBLIC_BASE_URL"},
		{"short jwt secret", func(t *testing.T) { t.Setenv("JWT_SECRET", "short") }, "JWT_SECRET"},
		{"short pepper", func(t *testing.T) { t.Setenv("TOKEN_PEPPER", "short") }, "TOKEN_PEPPER"},
		{"missing smtp host", func(t *testing.T) { t.Setenv("SMTP_HOST", "") }, "SMTP_HOST"},
		{"missing smtp from", func(t *testing.T) { t.Setenv("SMTP_FROM", "") }, "SMTP_FROM"},
		{"missing certificate", func(t *testing.T) { t.Setenv("ANDROID_CERT_SHA256", "") }, "ANDROID_CERT_SHA256"},
		{"fcm without credentials", func(t *testing.T) { t.Setenv("PUSH_MODE", "fcm") }, "FCM_CREDENTIALS_FILE"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			setProduction(t)
			tt.set(t)
			_, err := Load()
			if err == nil || !strings.Contains(err.Error(), tt.want) {
				t.Fatalf("expected error mentioning %s, got %v", tt.want, err)
			}
		})
	}
}

func TestProductionIgnoresDotEnv(t *testing.T) {
	setProduction(t)
	if err := os.WriteFile(".env", []byte("HTTP_ADDR=:1111\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.HTTPAddr != ":8080" {
		t.Errorf("HTTPAddr = %q, production must not read .env", cfg.HTTPAddr)
	}
}
