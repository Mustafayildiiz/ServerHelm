// Package mail renders the ServerHelm e-mails and delivers them over SMTP.
// Texts and layout follow docs/18-metinler.md ("E-postalar").
package mail

import (
	"context"
	"errors"
	"fmt"
	"time"
)

// Message is a rendered e-mail with HTML and plain-text bodies.
type Message struct {
	To      string
	Subject string
	HTML    string
	Text    string
}

// Sender delivers a single message.
type Sender interface {
	Send(ctx context.Context, msg Message) error
}

// Delivery limits from docs/moduller/hesap-ve-kimlik.md.
const (
	SendTimeout  = 10 * time.Second
	SendAttempts = 3
)

// Retrier retries a Sender, giving each attempt its own timeout.
type Retrier struct {
	Sender   Sender
	Attempts int
	Timeout  time.Duration
	// Backoff is the pause after the first failed attempt; it doubles each time.
	Backoff time.Duration
}

// NewRetrier wraps sender with the documented timeout and attempt count.
func NewRetrier(sender Sender) *Retrier {
	return &Retrier{Sender: sender, Attempts: SendAttempts, Timeout: SendTimeout, Backoff: time.Second}
}

// Send delivers msg, returning the joined errors when every attempt fails.
func (r *Retrier) Send(ctx context.Context, msg Message) error {
	var errs []error
	backoff := r.Backoff
	for attempt := 1; attempt <= r.Attempts; attempt++ {
		attemptCtx, cancel := context.WithTimeout(ctx, r.Timeout)
		err := r.Sender.Send(attemptCtx, msg)
		cancel()
		if err == nil {
			return nil
		}
		errs = append(errs, fmt.Errorf("attempt %d: %w", attempt, err))
		if attempt == r.Attempts {
			break
		}
		timer := time.NewTimer(backoff)
		select {
		case <-ctx.Done():
			timer.Stop()
			return errors.Join(append(errs, ctx.Err())...)
		case <-timer.C:
		}
		backoff *= 2
	}
	return errors.Join(errs...)
}
