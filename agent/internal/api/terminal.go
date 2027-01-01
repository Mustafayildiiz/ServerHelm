package api

import (
	"context"
	"net/http"
	"net/url"
	"regexp"
	"strings"

	"github.com/coder/websocket"
)

// maxStreamMessage is the largest message of a terminal stream.
const maxStreamMessage = 64 << 10

var terminalTokenPattern = regexp.MustCompile(`^shtrm_[!-~]{1,256}$`)

// IsTerminalToken reports whether s has the shape of a terminal key.
func (s Secret) IsTerminalToken() bool {
	return terminalTokenPattern.MatchString(string(s))
}

// EnableTerminal calls POST /terminal/enable. An earlier key stops working.
func (c *AgentClient) EnableTerminal(ctx context.Context) (Secret, error) {
	var resp struct {
		TerminalToken Secret `json:"terminal_token"`
	}
	err := c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/terminal/enable",
		out: &resp, status: http.StatusCreated,
	})
	return resp.TerminalToken, err
}

// DisableTerminal calls POST /terminal/disable, which also ends open terminals.
func (c *AgentClient) DisableTerminal(ctx context.Context) error {
	return c.do(ctx, call{
		method: http.MethodPost, route: basePath + "/terminal/disable", status: http.StatusNoContent,
	})
}

// Terminal returns a client that authenticates with the key of the terminal program.
func (c *Client) Terminal(token Secret) *TerminalClient {
	return &TerminalClient{client: c, token: token}
}

// TerminalClient calls the endpoints of the terminal program.
type TerminalClient struct {
	client *Client
	token  Secret
}

// Poll calls GET /terminal/poll, which the backend holds open for up to 25 seconds. It
// returns the sessions that wait for this server.
func (c *TerminalClient) Poll(ctx context.Context) ([]string, error) {
	var resp struct {
		Sessions []struct {
			ID string `json:"id"`
		} `json:"sessions"`
	}
	err := c.client.do(ctx, call{
		method: http.MethodGet, route: basePath + "/terminal/poll", token: c.token,
		out: &resp, status: http.StatusOK, timeout: longPollTimeout,
	})
	ids := make([]string, 0, len(resp.Sessions))
	for _, s := range resp.Sessions {
		ids = append(ids, s.ID)
	}
	return ids, err
}

// Stream connects to GET /terminal/{id}/stream.
func (c *TerminalClient) Stream(ctx context.Context, id string) (*websocket.Conn, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout) // only for the handshake
	defer cancel()
	target := strings.TrimSuffix(c.client.base.String(), "/") + basePath + "/terminal/" + url.PathEscape(id) + "/stream"
	conn, _, err := websocket.Dial(ctx, target, &websocket.DialOptions{ //nolint:bodyclose // not needed, see Dial
		HTTPClient: c.client.http,
		HTTPHeader: http.Header{"Authorization": {"Bearer " + string(c.token)}, "User-Agent": {c.client.userAgent}},
	})
	if err != nil {
		return nil, err
	}
	conn.SetReadLimit(maxStreamMessage)
	return conn, nil
}
