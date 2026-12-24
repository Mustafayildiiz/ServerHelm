package handler_test

import (
	"context"
	"sync"

	"github.com/Mustafayildiiz/ServerHelm/backend/internal/push"
)

// delivery is a push that reached a phone.
type delivery struct {
	Device string
	push.Message
}

// phones receives pushes instead of Firebase.
type phones struct {
	mu       sync.Mutex
	received []delivery
	tries    []string         // devices, also of failed pushes
	fail     map[string]error // by device
	// during runs while the push is on its way.
	during func(ctx context.Context)
}

func (p *phones) Send(ctx context.Context, device string, msg push.Message) error {
	p.mu.Lock()
	during, err := p.during, p.fail[device]
	p.tries = append(p.tries, device)
	p.mu.Unlock()
	if during != nil {
		during(ctx)
	}
	if err != nil {
		return err
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.received = append(p.received, delivery{device, msg})
	return nil
}
