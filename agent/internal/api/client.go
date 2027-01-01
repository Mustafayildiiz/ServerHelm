// Package api is the client of the agent API (/agent/v1) defined in
// docs/11-api-sozlesmesi.md.
package api

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const (
	basePath = "/agent/v1"

	// requestTimeout bounds an ordinary request, longPollTimeout one that the
	// backend may hold open for 25 seconds.
	requestTimeout  = 15 * time.Second
	longPollTimeout = 40 * time.Second

	maxResponseBytes = 1 << 20
)

// ErrInvalidURL means that the server address cannot be used.
var ErrInvalidURL = errors.New("server URL must be https (http is allowed for localhost only)")

// ParseURL validates a server address. Only https is accepted, except that
// http may be used for the host "localhost".
func ParseURL(raw string) (*url.URL, error) {
	u, err := url.Parse(raw)
	if err != nil {
		// The parse error repeats the address, which may hold credentials.
		return nil, ErrInvalidURL
	}
	if u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return nil, ErrInvalidURL
	}
	local := strings.EqualFold(u.Hostname(), "localhost")
	if u.Scheme != "https" && (u.Scheme != "http" || !local) {
		return nil, ErrInvalidURL
	}
	return u, nil
}

// Client calls the endpoints that need no agent token.
type Client struct {
	base      *url.URL
	userAgent string
	http      *http.Client
}

// New returns a client for the backend at serverURL. See ParseURL for the
// accepted addresses.
func New(serverURL, version string) (*Client, error) {
	base, err := ParseURL(serverURL)
	if err != nil {
		return nil, err
	}
	transport := http.DefaultTransport.(*http.Transport).Clone()
	// Without pings a connection that died silently would keep failing
	// requests long after the backend is reachable again.
	transport.HTTP2 = &http.HTTP2Config{
		SendPingTimeout: 30 * time.Second,
		PingTimeout:     10 * time.Second,
	}
	return &Client{
		base:      base,
		userAgent: "serverhelm-agent/" + version,
		http: &http.Client{
			Transport: transport,
			// A redirect could carry the token to another address or to http.
			CheckRedirect: func(*http.Request, []*http.Request) error {
				return http.ErrUseLastResponse
			},
		},
	}, nil
}

// ServerURL returns the address of the backend.
func (c *Client) ServerURL() *url.URL {
	return c.base
}

// Agent returns a client that authenticates with token.
func (c *Client) Agent(token Secret) *AgentClient {
	return &AgentClient{client: c, token: token}
}

// Health calls GET /healthz and returns nil when the backend is ready.
func (c *Client) Health(ctx context.Context) error {
	return c.do(ctx, call{method: http.MethodGet, route: "/healthz", status: http.StatusOK})
}

// PairStart calls POST /pair/start.
func (c *Client) PairStart(ctx context.Context, req PairStartRequest) (PairStartResponse, error) {
	var resp PairStartResponse
	err := c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/pair/start",
		in: req, out: &resp, status: http.StatusCreated,
	})
	return resp, err
}

// PairStatus calls GET /pair/status, which the backend holds open for up to 25
// seconds while the pairing is pending.
func (c *Client) PairStatus(ctx context.Context, pairingSecret Secret) (PairStatusResponse, error) {
	var resp PairStatusResponse
	err := c.do(ctx, call{
		method: http.MethodGet, route: basePath + "/pair/status", token: pairingSecret,
		out: &resp, status: http.StatusOK, timeout: longPollTimeout,
	})
	return resp, err
}

// AgentClient calls the endpoints that need an agent token.
type AgentClient struct {
	client *Client
	token  Secret
}

// Heartbeat calls POST /heartbeat.
func (c *AgentClient) Heartbeat(ctx context.Context, req HeartbeatRequest) (HeartbeatResponse, error) {
	var resp HeartbeatResponse
	err := c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/heartbeat",
		in: req, out: &resp, status: http.StatusOK,
	})
	return resp, err
}

// SendMetrics calls POST /metrics with at most MaxSamplesPerRequest samples.
func (c *AgentClient) SendMetrics(ctx context.Context, samples []Sample) (MetricsResponse, error) {
	if samples == nil {
		samples = []Sample{}
	}
	body := struct {
		Samples []Sample `json:"samples"`
	}{samples}
	var resp MetricsResponse
	err := c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/metrics",
		in: body, out: &resp, status: http.StatusOK,
	})
	return resp, err
}

// PutServices calls PUT /services. services is always the full list; services
// left out of it are marked as missing by the backend.
func (c *AgentClient) PutServices(ctx context.Context, services []AgentService) error {
	if services == nil {
		services = []AgentService{}
	}
	body := struct {
		Services []AgentService `json:"services"`
	}{services}
	return c.do(ctx, call{
		method: http.MethodPut, route: basePath + "/services",
		in: body, status: http.StatusNoContent,
	})
}

// PollCommands calls GET /commands/poll, which the backend holds open for up to
// 25 seconds. The list may be empty.
func (c *AgentClient) PollCommands(ctx context.Context) ([]AgentCommand, error) {
	var resp struct {
		Commands []AgentCommand `json:"commands"`
	}
	err := c.do(ctx, call{
		method: http.MethodGet, route: basePath + "/commands/poll",
		out: &resp, status: http.StatusOK, timeout: longPollTimeout,
	})
	return resp.Commands, err
}

// AckCommand calls POST /commands/{id}/ack. A command may be executed only when
// it returns nil.
func (c *AgentClient) AckCommand(ctx context.Context, id string) error {
	return c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/commands/{id}/ack", id: id,
		status: http.StatusNoContent,
	})
}

// SendResult calls POST /commands/{id}/result.
func (c *AgentClient) SendResult(ctx context.Context, id string, result CommandResult) error {
	return c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/commands/{id}/result", id: id,
		in: result, status: http.StatusNoContent,
	})
}

func (c *AgentClient) do(ctx context.Context, r call) error {
	r.token = c.token
	return c.client.do(ctx, r)
}

// call describes one request. Any status other than the documented one is an
// error, so that for example a 200 is never taken for an acknowledged command.
type call struct {
	method  string
	route   string
	id      string
	token   Secret
	in      any
	out     any
	status  int
	timeout time.Duration
}

func (c *Client) do(ctx context.Context, r call) error {
	if err := c.send(ctx, r); err != nil {
		// The route pattern is reported instead of the real path.
		return fmt.Errorf("%s %s: %w", r.method, r.route, err)
	}
	return nil
}

func (c *Client) send(ctx context.Context, r call) error {
	timeout := r.timeout
	if timeout == 0 {
		timeout = requestTimeout
	}
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	var reqBody io.Reader
	if r.in != nil {
		encoded, err := json.Marshal(r.in)
		if err != nil {
			return fmt.Errorf("encode request: %w", err)
		}
		reqBody = bytes.NewReader(encoded)
	}
	target := strings.TrimSuffix(c.base.String(), "/") + strings.Replace(r.route, "{id}", url.PathEscape(r.id), 1)
	req, err := http.NewRequestWithContext(ctx, r.method, target, reqBody)
	if err != nil {
		return errors.New("build request")
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("User-Agent", c.userAgent)
	if r.in != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if r.token != "" {
		req.Header.Set("Authorization", "Bearer "+string(r.token))
	}

	resp, err := c.http.Do(req)
	if err != nil {
		var urlErr *url.Error
		if errors.As(err, &urlErr) {
			return urlErr.Err
		}
		return err
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, maxResponseBytes))
	if err != nil {
		return fmt.Errorf("read response: %w", err)
	}
	if resp.StatusCode != r.status {
		return newError(resp, respBody)
	}
	if r.out == nil {
		return nil
	}
	if err := json.Unmarshal(respBody, r.out); err != nil {
		// The JSON error may quote the body, and the body may hold the token.
		return errors.New("response is not valid JSON")
	}
	return nil
}
