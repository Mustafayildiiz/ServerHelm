// Package apperr defines typed domain errors and maps them to HTTP status codes
// and Turkish user-facing messages defined in docs/11-api-sozlesmesi.md and
// docs/18-metinler.md.
package apperr

import (
	"errors"
	"net/http"
	"slices"
	"time"
)

// Code is a stable machine-readable API error code.
type Code string

// Error codes defined in docs/11-api-sozlesmesi.md.
const (
	CodeBadRequest Code = "bad_request"

	CodeUnauthorized       Code = "unauthorized"
	CodeTokenExpired       Code = "token_expired"
	CodeInvalidCredentials Code = "invalid_credentials"
	CodeRefreshInvalid     Code = "refresh_invalid"
	CodeAccountDisabled    Code = "account_disabled"
	CodeAgentRevoked       Code = "agent_revoked"

	CodeForbidden         Code = "forbidden"
	CodeEmailNotVerified  Code = "email_not_verified"
	CodeRoleCeiling       Code = "role_ceiling"
	CodePermissionCeiling Code = "permission_ceiling"

	CodeNotFound           Code = "not_found"
	CodePairingCodeInvalid Code = "pairing_code_invalid"
	CodeInviteNotFound     Code = "invite_not_found"

	CodeEmailTaken           Code = "email_taken"
	CodeEmailAlreadyVerified Code = "email_already_verified"
	CodeServerAlreadyPaired  Code = "server_already_paired"
	CodeAlreadyMember        Code = "already_member"
	CodeOwnerProtected       Code = "owner_protected"
	CodeNotOperator          Code = "not_operator"
	CodeCommandInProgress    Code = "command_in_progress"
	CodeServiceMissing       Code = "service_missing"
	CodeIdempotencyConflict  Code = "idempotency_conflict"
	CodeCommandFinished      Code = "command_finished"
	CodeAlertAlreadyResolved Code = "alert_already_resolved"
	CodeTerminalDisabled     Code = "terminal_disabled"
	CodeTerminalOffline      Code = "terminal_offline"
	CodeTerminalLimit        Code = "terminal_limit"
	CodeOwnedServersExist    Code = "owned_servers_exist"

	CodeCodeExpired      Code = "code_expired"
	CodeResetLinkInvalid Code = "reset_link_invalid"
	CodeInviteExpired    Code = "invite_expired"
	CodeInviteRevoked    Code = "invite_revoked"
	CodeInviteExhausted  Code = "invite_exhausted"

	CodeValidationFailed Code = "validation_failed"
	CodeCodeIncorrect    Code = "code_incorrect"

	CodeRateLimited Code = "rate_limited"

	CodeInternal Code = "internal"
)

type spec struct {
	status  int
	message string
}

var registry = map[Code]spec{
	CodeBadRequest: {http.StatusBadRequest, "İstek anlaşılamadı."},

	CodeUnauthorized:       {http.StatusUnauthorized, "Oturum bulunamadı. Yeniden giriş yap."},
	CodeTokenExpired:       {http.StatusUnauthorized, "Oturumun süresi doldu."},
	CodeInvalidCredentials: {http.StatusUnauthorized, "E-posta veya parola hatalı."},
	CodeRefreshInvalid:     {http.StatusUnauthorized, "Oturumun sona erdi. Yeniden giriş yap."},
	CodeAccountDisabled:    {http.StatusUnauthorized, "Bu hesap devre dışı bırakılmış."},
	CodeAgentRevoked:       {http.StatusUnauthorized, "Ajan anahtarı geçersiz. Sunucuyu yeniden eşleştir."},

	CodeForbidden:         {http.StatusForbidden, "Bu eylem için yetkin yok."},
	CodeEmailNotVerified:  {http.StatusForbidden, "Devam etmek için e-postanı doğrula."},
	CodeRoleCeiling:       {http.StatusForbidden, "Bu üye veya rol için işlem yapma yetkin yok."},
	CodePermissionCeiling: {http.StatusForbidden, "Kendinde olmayan bir yetkiyi veremezsin."},

	CodeNotFound:           {http.StatusNotFound, "Kayıt bulunamadı."},
	CodePairingCodeInvalid: {http.StatusNotFound, "Kod geçersiz veya süresi dolmuş. Terminalde yeni kod al."},
	CodeInviteNotFound:     {http.StatusNotFound, "Davet bulunamadı. Kodu kontrol et."},

	CodeEmailTaken:           {http.StatusConflict, "Bu e-posta adresi kullanılıyor."},
	CodeEmailAlreadyVerified: {http.StatusConflict, "E-posta adresin zaten doğrulanmış."},
	CodeServerAlreadyPaired:  {http.StatusConflict, "Bu sunucunun etkin bir ajanı var. Önce ajan anahtarını iptal et."},
	CodeAlreadyMember:        {http.StatusConflict, "Bu sunucunun zaten üyesisin."},
	CodeOwnerProtected:       {http.StatusConflict, "Sunucu sahibi çıkarılamaz ve yetkileri değiştirilemez."},
	CodeNotOperator:          {http.StatusConflict, "Servis izinleri yalnızca operatörler için ayarlanır."},
	CodeCommandInProgress:    {http.StatusConflict, "Bu serviste süren bir komut var. Bitmesini bekle."},
	CodeServiceMissing:       {http.StatusConflict, "Bu servis sunucudan kaldırılmış."},
	CodeIdempotencyConflict:  {http.StatusConflict, "İstek tekrarı uyuşmuyor. Yeniden dene."},
	CodeCommandFinished:      {http.StatusConflict, "Komut zaten sonuçlanmış."},
	CodeAlertAlreadyResolved: {http.StatusConflict, "Bu uyarı zaten çözülmüş."},
	CodeTerminalDisabled:     {http.StatusConflict, "Bu sunucuda terminal açılmamış."},
	CodeTerminalOffline:      {http.StatusConflict, "Sunucudaki terminal programı bağlı değil."},
	CodeTerminalLimit:        {http.StatusConflict, "Bu sunucuda en çok 3 terminal açık olabilir."},
	CodeOwnedServersExist:    {http.StatusConflict, "Hesabını silmeden önce sahibi olduğun sunucuları sil."},

	CodeCodeExpired:      {http.StatusGone, "Kodun süresi doldu. Yeni kod iste."},
	CodeResetLinkInvalid: {http.StatusGone, "Bu sıfırlama bağlantısı artık geçerli değil."},
	CodeInviteExpired:    {http.StatusGone, "Davetin süresi dolmuş."},
	CodeInviteRevoked:    {http.StatusGone, "Bu davet iptal edilmiş."},
	CodeInviteExhausted:  {http.StatusGone, "Davetin kullanım hakkı dolmuş."},

	CodeValidationFailed: {http.StatusUnprocessableEntity, "Bazı alanlar geçersiz."},
	CodeCodeIncorrect:    {http.StatusUnprocessableEntity, "Kod hatalı. Kontrol edip tekrar dene."},

	CodeRateLimited: {http.StatusTooManyRequests, "Çok fazla deneme yaptın. Biraz sonra yeniden dene."},

	CodeInternal: {http.StatusInternalServerError, "Beklenmeyen bir hata oluştu. Biraz sonra yeniden dene."},
}

// Common sentinel errors for errors.Is checks across service layers.
var (
	ErrBadRequest   = New(CodeBadRequest)
	ErrUnauthorized = New(CodeUnauthorized)
	ErrForbidden    = New(CodeForbidden)
	ErrNotFound     = New(CodeNotFound)
	ErrRateLimited  = New(CodeRateLimited)
	ErrInternal     = New(CodeInternal)
)

// Error is a typed domain error that translates directly into an HTTP error response.
type Error struct {
	Code       Code
	Status     int
	Message    string
	Fields     map[string]string
	RetryAfter time.Duration
	Cause      error
}

// Error implements the error interface.
func (e *Error) Error() string {
	if e.Cause != nil {
		return string(e.Code) + ": " + e.Cause.Error()
	}
	return string(e.Code) + ": " + e.Message
}

// Unwrap returns the underlying cause for errors.Is / errors.As.
func (e *Error) Unwrap() error {
	return e.Cause
}

// Is matches another *Error when both share the same Code.
func (e *Error) Is(target error) bool {
	var other *Error
	if errors.As(target, &other) {
		return e.Code == other.Code
	}
	return false
}

// New constructs an Error for code using its canonical HTTP status and Turkish message.
func New(code Code) *Error {
	s, ok := registry[code]
	if !ok {
		s = registry[CodeInternal]
		code = CodeInternal
	}
	return &Error{
		Code:    code,
		Status:  s.status,
		Message: s.message,
	}
}

// WithMessage constructs an Error for code with an explicit user-facing Turkish message.
func WithMessage(code Code, message string) *Error {
	e := New(code)
	e.Message = message
	return e
}

// Wrap constructs an Error for code preserving cause for server-side logging.
func Wrap(code Code, cause error) *Error {
	e := New(code)
	e.Cause = cause
	return e
}

// Validation constructs a 422 validation_failed Error with per-field Turkish messages.
func Validation(fields map[string]string) *Error {
	e := New(CodeValidationFailed)
	e.Fields = fields
	return e
}

// RateLimited constructs a 429 rate_limited Error carrying the Retry-After duration.
func RateLimited(retryAfter time.Duration) *Error {
	e := New(CodeRateLimited)
	e.RetryAfter = retryAfter
	return e
}

// FromError is the single translation point from any error to an HTTP-ready *Error.
// Unknown errors map to 500 internal without exposing internal details.
func FromError(err error) *Error {
	var appErr *Error
	if errors.As(err, &appErr) && appErr != nil {
		if appErr.Status == 0 || appErr.Message == "" {
			canon := New(appErr.Code)
			cp := *appErr
			if cp.Status == 0 {
				cp.Status = canon.Status
			}
			if cp.Message == "" {
				cp.Message = canon.Message
			}
			return &cp
		}
		return appErr
	}
	return Wrap(CodeInternal, err)
}

// AllCodes returns every registered error code in sorted order.
func AllCodes() []Code {
	codes := make([]Code, 0, len(registry))
	for c := range registry {
		codes = append(codes, c)
	}
	slices.Sort(codes)
	return codes
}
