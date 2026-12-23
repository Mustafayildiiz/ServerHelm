// Package config reads backend settings from environment variables.
package config

import (
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"
)

// Config holds every backend setting described in docs/12-kurulum-ve-yayin.md.
type Config struct {
	AppEnv             string
	HTTPAddr           string
	DatabaseURL        string
	PostgresPassword   string
	PublicBaseURL      string
	JWTSecret          string
	TokenPepper        string
	SMTPHost           string
	SMTPPort           int
	SMTPUsername       string
	SMTPPassword       string
	SMTPFrom           string
	PushMode           string
	FCMCredentialsFile string
	AndroidPackage     string
	AndroidCertSHA256  string
	TrustCFHeaders     bool
	TunnelToken        string
	OfflineAfter       time.Duration
	CommandTTL         time.Duration
	CommandExecTimeout time.Duration
	AccessTokenTTL     time.Duration
	RefreshTokenTTL    time.Duration
}

const minSecretLen = 32

// Load reads the configuration. Outside production it first loads the nearest
// .env file found by walking up from the working directory; variables already
// set in the environment take precedence over the file.
func Load() (Config, error) {
	if os.Getenv("APP_ENV") != "production" {
		wd, err := os.Getwd()
		if err != nil {
			return Config{}, fmt.Errorf("get working directory: %w", err)
		}
		if err := loadDotEnvUpward(wd); err != nil {
			return Config{}, fmt.Errorf("load .env: %w", err)
		}
	}

	var errs []error
	cfg := Config{
		AppEnv:             getString("APP_ENV", "development"),
		HTTPAddr:           getString("HTTP_ADDR", ":8080"),
		DatabaseURL:        os.Getenv("DATABASE_URL"),
		PostgresPassword:   os.Getenv("POSTGRES_PASSWORD"),
		PublicBaseURL:      os.Getenv("PUBLIC_BASE_URL"),
		JWTSecret:          os.Getenv("JWT_SECRET"),
		TokenPepper:        os.Getenv("TOKEN_PEPPER"),
		SMTPHost:           os.Getenv("SMTP_HOST"),
		SMTPUsername:       os.Getenv("SMTP_USERNAME"),
		SMTPPassword:       os.Getenv("SMTP_PASSWORD"),
		SMTPFrom:           os.Getenv("SMTP_FROM"),
		PushMode:           getString("PUSH_MODE", "log"),
		FCMCredentialsFile: os.Getenv("FCM_CREDENTIALS_FILE"),
		AndroidPackage:     getString("ANDROID_PACKAGE", "com.serverhelm.app"),
		AndroidCertSHA256:  os.Getenv("ANDROID_CERT_SHA256"),
		TunnelToken:        os.Getenv("TUNNEL_TOKEN"),
	}

	var err error
	if cfg.SMTPPort, err = getInt("SMTP_PORT", 1025); err != nil {
		errs = append(errs, err)
	}
	if cfg.TrustCFHeaders, err = getBool("TRUST_CF_HEADERS", false); err != nil {
		errs = append(errs, err)
	}
	durations := []struct {
		key string
		def time.Duration
		dst *time.Duration
	}{
		{"OFFLINE_AFTER", 90 * time.Second, &cfg.OfflineAfter},
		{"COMMAND_TTL", 5 * time.Minute, &cfg.CommandTTL},
		{"COMMAND_EXEC_TIMEOUT", 120 * time.Second, &cfg.CommandExecTimeout},
		{"ACCESS_TOKEN_TTL", 15 * time.Minute, &cfg.AccessTokenTTL},
		{"REFRESH_TOKEN_TTL", 30 * 24 * time.Hour, &cfg.RefreshTokenTTL},
	}
	for _, d := range durations {
		v, derr := getDuration(d.key, d.def)
		if derr != nil {
			errs = append(errs, derr)
			continue
		}
		*d.dst = v
	}

	if cfg.AppEnv != "development" && cfg.AppEnv != "production" {
		errs = append(errs, fmt.Errorf("APP_ENV must be development or production, got %q", cfg.AppEnv))
	}
	if cfg.PushMode != "log" && cfg.PushMode != "fcm" {
		errs = append(errs, fmt.Errorf("PUSH_MODE must be log or fcm, got %q", cfg.PushMode))
	}
	if cfg.DatabaseURL == "" {
		errs = append(errs, errors.New("DATABASE_URL is required"))
	}

	if cfg.AppEnv == "production" {
		errs = append(errs, validateProduction(cfg)...)
	}

	if len(errs) > 0 {
		return Config{}, fmt.Errorf("invalid configuration: %w", errors.Join(errs...))
	}
	return cfg, nil
}

func validateProduction(cfg Config) []error {
	var errs []error
	required := map[string]string{
		"PUBLIC_BASE_URL":     cfg.PublicBaseURL,
		"SMTP_HOST":           cfg.SMTPHost,
		"SMTP_FROM":           cfg.SMTPFrom,
		"ANDROID_CERT_SHA256": cfg.AndroidCertSHA256,
	}
	for _, key := range []string{"PUBLIC_BASE_URL", "SMTP_HOST", "SMTP_FROM", "ANDROID_CERT_SHA256"} {
		if required[key] == "" {
			errs = append(errs, fmt.Errorf("%s is required in production", key))
		}
	}
	if cfg.SMTPPort <= 0 {
		errs = append(errs, errors.New("SMTP_PORT must be positive in production"))
	}
	if len(cfg.JWTSecret) < minSecretLen {
		errs = append(errs, fmt.Errorf("JWT_SECRET must be at least %d bytes in production", minSecretLen))
	}
	if len(cfg.TokenPepper) < minSecretLen {
		errs = append(errs, fmt.Errorf("TOKEN_PEPPER must be at least %d bytes in production", minSecretLen))
	}
	if cfg.PushMode == "fcm" && cfg.FCMCredentialsFile == "" {
		errs = append(errs, errors.New("FCM_CREDENTIALS_FILE is required when PUSH_MODE=fcm"))
	}
	return errs
}

func getString(key, def string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return def
}

func getInt(key string, def int) (int, error) {
	v := os.Getenv(key)
	if v == "" {
		return def, nil
	}
	n, err := strconv.Atoi(strings.TrimSpace(v))
	if err != nil {
		return 0, fmt.Errorf("%s must be an integer: %w", key, err)
	}
	return n, nil
}

func getBool(key string, def bool) (bool, error) {
	v := os.Getenv(key)
	if v == "" {
		return def, nil
	}
	b, err := strconv.ParseBool(strings.TrimSpace(v))
	if err != nil {
		return false, fmt.Errorf("%s must be a boolean: %w", key, err)
	}
	return b, nil
}

func getDuration(key string, def time.Duration) (time.Duration, error) {
	v := os.Getenv(key)
	if v == "" {
		return def, nil
	}
	d, err := time.ParseDuration(strings.TrimSpace(v))
	if err != nil {
		return 0, fmt.Errorf("%s must be a duration like 90s: %w", key, err)
	}
	return d, nil
}
