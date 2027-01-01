-- The terminal program of a server has its own key, see docs/20-terminal.md.
ALTER TABLE agents
    ADD COLUMN terminal_token_hash   text UNIQUE,
    ADD COLUMN terminal_enabled_at   timestamptz,
    ADD COLUMN terminal_last_seen_at timestamptz;

INSERT INTO permissions (code, description) VALUES ('terminal.open', 'Open a terminal on the server');

-- No preset contains it; only the owner has it from the start.
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000001', id FROM permissions WHERE code = 'terminal.open';
