package api

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"
)

// Error codes of docs/11 that the agent acts on.
const (
	CodeUnauthorized    = "unauthorized"
	CodeAgentRevoked    = "agent_revoked"
	CodeNotFound        = "not_found"
	CodeCommandFinished = "command_finished"
	CodeRateLimited     = "rate_limited"
)

// Error is a response with an unexpected HTTP status.
type Error struct {
	// Status is the HTTP status code.
	Status int
	// Code is error.code of the response, or empty when the body is not a
	// ServerHelm error (for example an HTML page of a proxy).
	Code string
	// Message is the Turkish, user-visible error.message.
	Message string
	// RequestID identifies the request in the backend log.
	RequestID string
	// RetryAfter is the parsed Retry-After header, or zero.
	RetryAfter time.Duration
}

// Error implements error. The response body is never part of the text.
func (e *Error) Error() string {
	var b strings.Builder
	fmt.Fprintf(&b, "unexpected status %d", e.Status)
	if e.Code != "" {
		fmt.Fprintf(&b, " %q", e.Code)
	}
	if e.RequestID != "" {
		fmt.Fprintf(&b, " (request %q)", e.RequestID)
	}
	return b.String()
}

// HasCode reports whether err is an *Error with the given code.
func HasCode(err error, code string) bool {
	var apiErr *Error
	return errors.As(err, &apiErr) && apiErr.Code == code
}

// IsRevoked reports whether the backend rejected the agent token for good. A
// bare 401 does not count, because a proxy in between can send one too.
func IsRevoked(err error) bool {
	return HasCode(err, CodeAgentRevoked)
}

// IsTemporary reports whether repeating the request can help: network errors,
// unreadable responses, 5xx and 429.
func IsTemporary(err error) bool {
	if err == nil {
		return false
	}
	var apiErr *Error
	if !errors.As(err, &apiErr) {
		return true
	}
	return apiErr.Status >= http.StatusInternalServerError || apiErr.Status == http.StatusTooManyRequests
}

func newError(resp *http.Response, body []byte) *Error {
	apiErr := &Error{Status: resp.StatusCode}
	if seconds, err := strconv.Atoi(resp.Header.Get("Retry-After")); err == nil && seconds > 0 {
		apiErr.RetryAfter = time.Duration(seconds) * time.Second
	}
	var envelope struct {
		Error struct {
			Code    string `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
		RequestID string `json:"request_id"`
	}
	if json.Unmarshal(body, &envelope) == nil {
		apiErr.Code = envelope.Error.Code
		apiErr.Message = envelope.Error.Message
		apiErr.RequestID = envelope.RequestID
	}
	return apiErr
}
