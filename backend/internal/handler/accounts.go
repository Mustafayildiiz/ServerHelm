package handler

import (
	"net/http"
	"regexp"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/httpx"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/repository"
	"github.com/Mustafayildiiz/ServerHelm/backend/internal/service"
)

var verificationCodePattern = regexp.MustCompile(`^[0-9]{6}$`)

func (a *API) accountRoutes() []Route {
	return []Route{
		{Method: http.MethodPost, Path: "/api/v1/auth/register", Access: AccessPublic, Limit: a.limitByIP(5, time.Hour), Handler: a.register},
		{Method: http.MethodPost, Path: "/api/v1/auth/login", Access: AccessPublic, Limit: a.limitByIP(10, time.Minute), Handler: a.login},
		{Method: http.MethodPost, Path: "/api/v1/auth/refresh", Access: AccessPublic, Handler: a.refresh},
		{Method: http.MethodPost, Path: "/api/v1/auth/logout", Access: AccessPublic, Handler: a.logout},
		{Method: http.MethodPost, Path: "/api/v1/auth/forgot-password", Access: AccessPublic, Limit: a.limitByIP(10, time.Hour), Handler: a.forgotPassword},
		{Method: http.MethodPost, Path: "/api/v1/auth/reset-password", Access: AccessPublic, Handler: a.resetPassword},
		{Method: http.MethodPost, Path: "/api/v1/auth/verify-email", Access: AccessSignedIn, Handler: a.verifyEmail},
		{Method: http.MethodPost, Path: "/api/v1/auth/resend-verification", Access: AccessSignedIn, Handler: a.resendVerification},
		{Method: http.MethodGet, Path: "/api/v1/me", Access: AccessSignedIn, Handler: a.getMe},
		{Method: http.MethodPatch, Path: "/api/v1/me", Access: AccessVerified, Handler: a.updateMe},
		{Method: http.MethodPatch, Path: "/api/v1/me/email", Access: AccessSignedIn, Handler: a.changeEmail},
		{Method: http.MethodPost, Path: "/api/v1/me/password", Access: AccessVerified, Handler: a.changePassword},
		{Method: http.MethodPost, Path: "/api/v1/me/delete", Access: AccessSignedIn, Handler: a.deleteAccount},
	}
}

type userResponse struct {
	ID            uuid.UUID `json:"id"`
	Email         string    `json:"email"`
	DisplayName   string    `json:"display_name"`
	EmailVerified bool      `json:"email_verified"`
	CreatedAt     time.Time `json:"created_at"`
}

func newUserResponse(u repository.User) userResponse {
	return userResponse{
		ID:            u.ID,
		Email:         u.Email,
		DisplayName:   u.DisplayName,
		EmailVerified: u.EmailVerifiedAt != nil,
		CreatedAt:     u.CreatedAt.UTC(), // pgx returns the process's local zone
	}
}

type authResponse struct {
	AccessToken     string       `json:"access_token"`
	AccessExpiresIn int          `json:"access_expires_in"`
	RefreshToken    string       `json:"refresh_token"`
	User            userResponse `json:"user"`
}

func writeSession(w http.ResponseWriter, status int, s service.Session) {
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, status, authResponse{
		AccessToken:     s.AccessToken,
		AccessExpiresIn: int(s.ExpiresIn.Seconds()),
		RefreshToken:    s.RefreshToken,
		User:            newUserResponse(s.User),
	})
}

func (a *API) register(w http.ResponseWriter, r *http.Request) {
	var req struct {
		DisplayName string `json:"display_name"`
		Email       string `json:"email"`
		Password    string `json:"password"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req.DisplayName, req.Email = httpx.Trim(req.DisplayName), httpx.Trim(req.Email)
	v := httpx.NewValidator()
	v.DisplayName("display_name", req.DisplayName)
	v.Email("email", req.Email)
	v.Password("password", req.Password)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	session, err := a.accounts.Register(r.Context(), req.DisplayName, req.Email, req.Password)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	writeSession(w, http.StatusCreated, session)
}

func (a *API) login(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email       string `json:"email"`
		Password    string `json:"password"`
		DeviceLabel string `json:"device_label"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req.Email = httpx.Trim(req.Email)
	v := httpx.NewValidator()
	v.Email("email", req.Email)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	session, err := a.accounts.Login(r.Context(), req.Email, req.Password, req.DeviceLabel)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	writeSession(w, http.StatusOK, session)
}

func (a *API) refresh(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	session, err := a.accounts.Refresh(r.Context(), req.RefreshToken)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	writeSession(w, http.StatusOK, session)
}

func (a *API) logout(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
		FCMToken     string `json:"fcm_token"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.accounts.Logout(r.Context(), req.RefreshToken, req.FCMToken); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) forgotPassword(w http.ResponseWriter, r *http.Request) {
	email, ok := decodeEmail(w, r)
	if !ok {
		return
	}
	if err := a.accounts.RequestPasswordReset(email); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusAccepted)
}

func (a *API) resetPassword(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Token    string `json:"token"`
		Password string `json:"password"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	v.Password("password", req.Password)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.accounts.ResetPassword(r.Context(), req.Token, req.Password, a.clientAddr(r)); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) verifyEmail(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Code string `json:"code"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	// The e-mail shows the code as "482 915"; accept it pasted as is.
	code := strings.Join(strings.Fields(req.Code), "")
	if !verificationCodePattern.MatchString(code) {
		v := httpx.NewValidator()
		v.Add("code", "Geçersiz değer.")
		httpx.WriteError(w, r, v.Err())
		return
	}
	user, err := a.accounts.VerifyEmail(r.Context(), principal(r).User.ID, code)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newUserResponse(user))
}

func (a *API) resendVerification(w http.ResponseWriter, r *http.Request) {
	if err := a.accounts.ResendVerification(r.Context(), principal(r).User.ID); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusAccepted)
}

func (a *API) getMe(w http.ResponseWriter, r *http.Request) {
	httpx.JSON(w, http.StatusOK, newUserResponse(principal(r).User))
}

func (a *API) updateMe(w http.ResponseWriter, r *http.Request) {
	var req struct {
		DisplayName string `json:"display_name"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	req.DisplayName = httpx.Trim(req.DisplayName)
	v := httpx.NewValidator()
	v.DisplayName("display_name", req.DisplayName)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	user, err := a.accounts.UpdateDisplayName(r.Context(), principal(r).User.ID, req.DisplayName)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newUserResponse(user))
}

func (a *API) changeEmail(w http.ResponseWriter, r *http.Request) {
	email, ok := decodeEmail(w, r)
	if !ok {
		return
	}
	user, err := a.accounts.ChangeEmail(r.Context(), principal(r).User.ID, email)
	if err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, newUserResponse(user))
}

func (a *API) changePassword(w http.ResponseWriter, r *http.Request) {
	var req struct {
		CurrentPassword string `json:"current_password"`
		NewPassword     string `json:"new_password"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	v := httpx.NewValidator()
	v.Password("new_password", req.NewPassword)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.accounts.ChangePassword(r.Context(), principal(r), req.CurrentPassword, req.NewPassword, a.clientAddr(r)); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

func (a *API) deleteAccount(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Password string `json:"password"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	if err := a.accounts.DeleteAccount(r.Context(), principal(r), req.Password); err != nil {
		httpx.WriteError(w, r, err)
		return
	}
	httpx.NoContent(w)
}

// decodeEmail reads an {"email"} body, writing the error response itself on failure.
func decodeEmail(w http.ResponseWriter, r *http.Request) (string, bool) {
	var req struct {
		Email string `json:"email"`
	}
	if err := httpx.DecodeJSON(w, r, &req); err != nil {
		httpx.WriteError(w, r, err)
		return "", false
	}
	req.Email = httpx.Trim(req.Email)
	v := httpx.NewValidator()
	v.Email("email", req.Email)
	if err := v.Err(); err != nil {
		httpx.WriteError(w, r, err)
		return "", false
	}
	return req.Email, true
}
