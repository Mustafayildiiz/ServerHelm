DELETE FROM permissions WHERE code = 'terminal.open';

ALTER TABLE agents
    DROP COLUMN terminal_token_hash,
    DROP COLUMN terminal_enabled_at,
    DROP COLUMN terminal_last_seen_at;
