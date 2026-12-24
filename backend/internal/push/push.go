// Package push delivers notifications to phones, over Firebase Cloud Messaging or, for
// development and tests, only to the log.
package push

import (
	"context"
	"errors"
	"log/slog"

	"github.com/google/uuid"
)

// ErrUnregistered means that a device token is not in use any more, for example because
// the app was removed from the phone.
var ErrUnregistered = errors.New("device is not registered")

// Message is a notification about an alert.
type Message struct {
	Title    string
	Body     string
	AlertID  uuid.UUID
	ServerID uuid.UUID
}

// Sender delivers a message to one device. Its errors never contain the device token.
type Sender interface {
	Send(ctx context.Context, deviceToken string, msg Message) error
}

// LogSender writes messages to the log instead of sending them.
type LogSender struct {
	logger *slog.Logger
}

// NewLogSender returns a LogSender.
func NewLogSender(logger *slog.Logger) *LogSender {
	return &LogSender{logger: logger}
}

// Send implements Sender. The device token stays out of the log.
func (s *LogSender) Send(ctx context.Context, _ string, msg Message) error {
	s.logger.InfoContext(ctx, "push", "title", msg.Title, "body", msg.Body, "alert_id", msg.AlertID, "server_id", msg.ServerID)
	return nil
}
