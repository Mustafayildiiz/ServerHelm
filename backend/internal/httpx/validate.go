package httpx

import (
	"fmt"
	"net/mail"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/apperr"
)

// Trim strips leading and trailing whitespace from text fields before validation.
// Passwords must NOT be passed through Trim.
func Trim(s string) string {
	return strings.TrimSpace(s)
}

// Validator collects per-field validation errors matching docs/18-metinler.md.
type Validator struct {
	fields map[string]string
}

// NewValidator returns an empty Validator.
func NewValidator() *Validator {
	return &Validator{}
}

// Add records a validation error for field if one has not already been recorded.
func (v *Validator) Add(field, message string) {
	if v.fields == nil {
		v.fields = make(map[string]string)
	}
	if _, exists := v.fields[field]; !exists {
		v.fields[field] = message
	}
}

// Err returns a 422 validation_failed error if any field failed validation, or nil.
func (v *Validator) Err() error {
	if len(v.fields) == 0 {
		return nil
	}
	return apperr.Validation(v.fields)
}

// DisplayName validates a user display name (1-80 characters).
func (v *Validator) DisplayName(field, value string) {
	n := utf8.RuneCountInString(value)
	if n < 1 || n > 80 {
		v.Add(field, "Ad 1-80 karakter olmalı.")
	}
	v.noNUL(field, value)
}

// Email validates a bare email address up to 254 characters.
func (v *Validator) Email(field, value string) {
	if value == "" || len(value) > 254 || strings.ContainsAny(value, " \t\r\n") {
		v.Add(field, "Geçerli bir e-posta adresi gir.")
		return
	}
	addr, err := mail.ParseAddress(value)
	if err != nil || addr.Address != value {
		v.Add(field, "Geçerli bir e-posta adresi gir.")
		return
	}
	_, domain, ok := strings.Cut(value, "@")
	if !ok || domain == "" || !strings.Contains(domain, ".") || strings.HasPrefix(domain, ".") || strings.HasSuffix(domain, ".") {
		v.Add(field, "Geçerli bir e-posta adresi gir.")
	}
}

// Password validates a password length (10-128 characters, untrimmed).
func (v *Validator) Password(field, value string) {
	n := utf8.RuneCountInString(value)
	if n < 10 {
		v.Add(field, "Parola en az 10 karakter olmalı.")
	} else if n > 128 {
		v.Add(field, "Parola en çok 128 karakter olabilir.")
	}
}

// ServerName validates a server name (1-60 characters).
func (v *Validator) ServerName(field, value string) {
	n := utf8.RuneCountInString(value)
	if n < 1 || n > 60 {
		v.Add(field, "Sunucu adı 1-60 karakter olmalı.")
	}
	v.noNUL(field, value)
}

// Description validates an optional server description (at most 200 characters).
func (v *Validator) Description(field, value string) {
	if utf8.RuneCountInString(value) > 200 {
		v.Add(field, "Açıklama en çok 200 karakter olabilir.")
	}
	v.noNUL(field, value)
}

// noNUL rejects the one character that PostgreSQL text cannot store.
func (v *Validator) noNUL(field, value string) {
	if strings.ContainsRune(value, 0) {
		v.Add(field, "Geçersiz değer.")
	}
}

// MaxUses validates invite link max_uses (1-50).
func (v *Validator) MaxUses(field string, value int) {
	if value < 1 || value > 50 {
		v.Add(field, "Kullanım sayısı 1-50 arasında olmalı.")
	}
}

// ExpiresInDays validates invite expiry choice (1, 7, or 30 days).
func (v *Validator) ExpiresInDays(field string, value int) {
	if value != 1 && value != 7 && value != 30 {
		v.Add(field, "Süre 1, 7 veya 30 gün olmalı.")
	}
}

// Threshold validates a numeric alert threshold in [minVal, maxVal].
func (v *Validator) Threshold(field string, value, minVal, maxVal float64) {
	if value < minVal || value > maxVal {
		v.Add(field, fmt.Sprintf("Eşik %g-%g arasında olmalı.", minVal, maxVal))
	}
}

// DurationS validates an alert rule duration in [minVal, maxVal] seconds.
func (v *Validator) DurationS(field string, value, minVal, maxVal int) {
	if value < minVal || value > maxVal {
		v.Add(field, fmt.Sprintf("Süre %d-%d saniye arasında olmalı.", minVal, maxVal))
	}
}

// Lines validates log tail line count (1-500).
func (v *Validator) Lines(field string, value int) {
	if value < 1 || value > 500 {
		v.Add(field, "Satır sayısı 1-500 arasında olmalı.")
	}
}

// QuietHours validates that quiet_start and quiet_end are either both omitted
// or both valid HH:MM timestamps and distinct.
func (v *Validator) QuietHours(start, end *string) {
	const msg = "Sessiz saatin başlangıcı ve bitişi birlikte girilmeli."
	hasStart := start != nil && *start != ""
	hasEnd := end != nil && *end != ""
	if !hasStart && !hasEnd {
		return
	}
	if hasStart != hasEnd {
		v.Add("quiet_start", msg)
		return
	}
	from, err := time.Parse("15:04", *start)
	if err != nil {
		v.Add("quiet_start", "Geçersiz değer.")
		return
	}
	to, err := time.Parse("15:04", *end)
	if err != nil {
		v.Add("quiet_end", "Geçersiz değer.")
		return
	}
	if from.Equal(to) {
		v.Add("quiet_start", "Başlangıç ve bitiş saati aynı olamaz.")
	}
}
