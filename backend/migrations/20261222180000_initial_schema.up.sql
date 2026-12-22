-- ServerHelm initial schema (28 tables, PostgreSQL 15+).
-- Source of truth: docs/04-veritabani.md

-- 1. Identity
CREATE TABLE users (
    id                uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    email             text        NOT NULL UNIQUE CHECK (email = lower(email)),
    password_hash     text        NOT NULL,
    display_name      text        NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 80),
    status            text        NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'disabled')),
    email_verified_at timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now(),
    last_login_at     timestamptz
);

CREATE TABLE refresh_tokens (
    id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    family_id    uuid        NOT NULL,
    token_hash   text        NOT NULL UNIQUE,
    device_label text,
    expires_at   timestamptz NOT NULL,
    revoked_at   timestamptz,
    created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_refresh_tokens_user_id ON refresh_tokens (user_id);
CREATE INDEX idx_refresh_tokens_family_id ON refresh_tokens (family_id);

CREATE TABLE user_tokens (
    id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    purpose    text        NOT NULL CHECK (purpose IN ('email_verify', 'password_reset')),
    token_hash text        NOT NULL,
    attempts   int         NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    expires_at timestamptz NOT NULL,
    used_at    timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_user_tokens_user_purpose ON user_tokens (user_id, purpose);
CREATE INDEX idx_user_tokens_token_hash ON user_tokens (token_hash);

-- 2. RBAC reference tables
CREATE TABLE roles (
    id          uuid PRIMARY KEY,
    name        text NOT NULL UNIQUE CHECK (name IN ('owner', 'admin', 'operator', 'viewer')),
    description text NOT NULL
);

CREATE TABLE permissions (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    code        text NOT NULL UNIQUE,
    description text NOT NULL
);

CREATE TABLE role_permissions (
    role_id       uuid NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    permission_id uuid NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    PRIMARY KEY (role_id, permission_id)
);

-- 3. Infrastructure
CREATE TABLE servers (
    id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    name         text        NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
    description  text        CHECK (description IS NULL OR char_length(description) <= 200),
    owner_id     uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    status       text        NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'online', 'offline')),
    last_seen_at timestamptz,
    booted_at    timestamptz,
    os_info      text,
    created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE server_status_events (
    id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id   uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    status      text        NOT NULL CHECK (status IN ('online', 'offline')),
    occurred_at timestamptz NOT NULL
);
CREATE INDEX idx_server_status_events_server_time ON server_status_events (server_id, occurred_at);

CREATE TABLE agents (
    id                  uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id           uuid        REFERENCES servers(id) ON DELETE CASCADE,
    token_hash          text        UNIQUE,
    pairing_code_hash   text,
    pairing_secret_hash text        NOT NULL,
    pairing_expires_at  timestamptz NOT NULL,
    paired_at           timestamptz,
    version             text,
    last_heartbeat_at   timestamptz,
    revoked_at          timestamptz,
    created_at          timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX idx_agents_active_server ON agents (server_id) WHERE revoked_at IS NULL;
CREATE UNIQUE INDEX idx_agents_pairing_code_hash ON agents (pairing_code_hash) WHERE pairing_code_hash IS NOT NULL;

CREATE TABLE services (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id       uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    external_ref    text        NOT NULL,
    name            text        NOT NULL,
    kind            text        NOT NULL CHECK (kind IN ('container', 'game_server')),
    image           text        NOT NULL,
    mem_limit_bytes bigint      CHECK (mem_limit_bytes IS NULL OR mem_limit_bytes >= 0),
    status          text        NOT NULL CHECK (status IN ('running', 'stopped', 'restarting', 'unhealthy', 'missing')),
    stop_expected   boolean     NOT NULL DEFAULT false,
    last_seen_at    timestamptz NOT NULL DEFAULT now(),
    created_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (server_id, external_ref)
);

CREATE TABLE service_events (
    id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    service_id  uuid        NOT NULL REFERENCES services(id) ON DELETE CASCADE,
    from_status text        CHECK (from_status IS NULL OR from_status IN ('running', 'stopped', 'restarting', 'unhealthy', 'missing')),
    to_status   text        NOT NULL CHECK (to_status IN ('running', 'stopped', 'restarting', 'unhealthy', 'missing')),
    occurred_at timestamptz NOT NULL
);
CREATE INDEX idx_service_events_service_time ON service_events (service_id, occurred_at DESC);

-- 4. Membership, permissions, invites
CREATE TABLE server_members (
    id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id  uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    user_id    uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    role_id    uuid        NOT NULL REFERENCES roles(id) ON DELETE RESTRICT,
    invited_by uuid        REFERENCES users(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (server_id, user_id)
);
CREATE UNIQUE INDEX idx_server_members_single_owner ON server_members (server_id)
    WHERE role_id = '00000000-0000-0000-0000-000000000001';

CREATE TABLE service_permissions (
    id               uuid    PRIMARY KEY DEFAULT gen_random_uuid(),
    server_member_id uuid    NOT NULL REFERENCES server_members(id) ON DELETE CASCADE,
    service_id       uuid    NOT NULL REFERENCES services(id) ON DELETE CASCADE,
    can_start        boolean NOT NULL DEFAULT false,
    can_stop         boolean NOT NULL DEFAULT false,
    can_restart      boolean NOT NULL DEFAULT false,
    can_logs         boolean NOT NULL DEFAULT false,
    UNIQUE (server_member_id, service_id)
);

CREATE TABLE invite_links (
    id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id  uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    role_id    uuid        NOT NULL REFERENCES roles(id) ON DELETE RESTRICT,
    code_hash  text        NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    max_uses   int         NOT NULL CHECK (max_uses BETWEEN 1 AND 50),
    used_count int         NOT NULL DEFAULT 0 CHECK (used_count >= 0 AND used_count <= max_uses),
    created_by uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    revoked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);

-- 5. Telemetry
CREATE TABLE metric_samples (
    server_id  uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    ts         timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT now(),
    cpu_pct    real        NOT NULL,
    mem_pct    real        NOT NULL,
    disk_pct   real        NOT NULL,
    temp_c     real,
    net_rx_bps bigint      NOT NULL,
    net_tx_bps bigint      NOT NULL,
    PRIMARY KEY (server_id, ts)
);

CREATE TABLE metric_rollups (
    server_id    uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    bucket_start timestamptz NOT NULL,
    sample_count int         NOT NULL CHECK (sample_count >= 0),
    cpu_avg      real        NOT NULL,
    cpu_max      real        NOT NULL,
    mem_avg      real        NOT NULL,
    mem_max      real        NOT NULL,
    disk_max     real        NOT NULL,
    temp_max     real,
    PRIMARY KEY (server_id, bucket_start)
);

-- 6. Alerts and notifications
CREATE TABLE alert_rules (
    id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id  uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    service_id uuid        REFERENCES services(id) ON DELETE CASCADE,
    metric     text        NOT NULL CHECK (metric IN ('cpu', 'mem', 'disk', 'temp', 'agent_offline', 'service_down')),
    operator   text        CHECK (operator IS NULL OR operator IN ('gt', 'lt')),
    threshold  real,
    duration_s int         NOT NULL CHECK (duration_s > 0),
    severity   text        NOT NULL CHECK (severity IN ('warning', 'critical')),
    enabled    boolean     NOT NULL DEFAULT true,
    created_by uuid        REFERENCES users(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT chk_alert_rules_metric_threshold CHECK (
        (metric IN ('cpu', 'mem', 'disk', 'temp') AND operator IS NOT NULL AND threshold IS NOT NULL AND service_id IS NULL)
        OR (metric = 'agent_offline' AND operator IS NULL AND threshold IS NULL AND service_id IS NULL)
        OR (metric = 'service_down' AND operator IS NULL AND threshold IS NULL)
    )
);

CREATE TABLE alerts (
    id                   uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    rule_id              uuid        REFERENCES alert_rules(id) ON DELETE SET NULL,
    server_id            uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    service_id           uuid        REFERENCES services(id) ON DELETE CASCADE,
    metric               text        NOT NULL CHECK (metric IN ('cpu', 'mem', 'disk', 'temp', 'agent_offline', 'service_down')),
    severity             text        NOT NULL CHECK (severity IN ('warning', 'critical')),
    threshold            real,
    value                real,
    title                text        NOT NULL,
    status               text        NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'acknowledged', 'resolved')),
    opened_at            timestamptz NOT NULL DEFAULT now(),
    acknowledged_by      uuid        REFERENCES users(id) ON DELETE RESTRICT,
    acknowledged_at      timestamptz,
    resolved_by          uuid        REFERENCES users(id) ON DELETE RESTRICT,
    resolved_at          timestamptz,
    condition_cleared_at timestamptz
);
CREATE UNIQUE INDEX idx_alerts_active_dedup ON alerts (rule_id, service_id) NULLS NOT DISTINCT
    WHERE condition_cleared_at IS NULL AND rule_id IS NOT NULL;
CREATE INDEX idx_alerts_server_status_opened ON alerts (server_id, status, opened_at DESC);

CREATE TABLE notifications (
    id            uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    alert_id      uuid        REFERENCES alerts(id) ON DELETE SET NULL,
    title         text        NOT NULL,
    body          text        NOT NULL,
    read_at       timestamptz,
    push_status   text        NOT NULL DEFAULT 'pending' CHECK (push_status IN ('pending', 'sent', 'failed', 'skipped')),
    push_attempts int         NOT NULL DEFAULT 0 CHECK (push_attempts >= 0),
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_notifications_user_created ON notifications (user_id, created_at DESC);
CREATE INDEX idx_notifications_pending_created ON notifications (created_at) WHERE push_status = 'pending';

CREATE TABLE notification_preferences (
    id           uuid    PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      uuid    NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    server_id    uuid    REFERENCES servers(id) ON DELETE CASCADE,
    push_enabled boolean NOT NULL DEFAULT true,
    alert_kinds  text[]  NOT NULL DEFAULT ARRAY['cpu','mem','disk','temp','agent_offline','service_down'],
    quiet_start  time,
    quiet_end    time,
    timezone     text    NOT NULL DEFAULT 'Europe/Istanbul',
    CHECK ((quiet_start IS NULL) = (quiet_end IS NULL)),
    CONSTRAINT uq_notification_preferences_user_server UNIQUE NULLS NOT DISTINCT (user_id, server_id)
);

CREATE TABLE device_tokens (
    id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    fcm_token    text        NOT NULL UNIQUE,
    platform     text        NOT NULL CHECK (platform IN ('android')),
    last_used_at timestamptz NOT NULL DEFAULT now(),
    created_at   timestamptz NOT NULL DEFAULT now()
);

-- 7. Commands
CREATE TABLE commands (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id       uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    service_id      uuid        NOT NULL REFERENCES services(id) ON DELETE CASCADE,
    requested_by    uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    action          text        NOT NULL CHECK (action IN ('start', 'stop', 'restart', 'logs_tail')),
    args            jsonb       NOT NULL DEFAULT '{}'::jsonb,
    status          text        NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'sent', 'acked', 'succeeded', 'failed', 'rejected', 'timeout')),
    idempotency_key uuid        NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now(),
    sent_at         timestamptz,
    acked_at        timestamptz,
    finished_at     timestamptz,
    expires_at      timestamptz NOT NULL,
    UNIQUE (requested_by, idempotency_key)
);
CREATE UNIQUE INDEX idx_commands_single_active_lifecycle ON commands (service_id)
    WHERE status IN ('queued', 'sent', 'acked') AND action <> 'logs_tail';
CREATE INDEX idx_commands_server_status_created ON commands (server_id, status, created_at);
CREATE INDEX idx_commands_service_created ON commands (service_id, created_at DESC);

CREATE TABLE command_results (
    id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    command_id  uuid        NOT NULL UNIQUE REFERENCES commands(id) ON DELETE CASCADE,
    success     boolean     NOT NULL,
    message     text,
    output      text,
    finished_at timestamptz NOT NULL
);

-- 8. Audit logs
CREATE TABLE audit_logs (
    id            uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_user_id uuid        REFERENCES users(id) ON DELETE RESTRICT,
    server_id     uuid        REFERENCES servers(id) ON DELETE SET NULL,
    action        text        NOT NULL,
    result        text        NOT NULL CHECK (result IN ('success', 'denied', 'failed')),
    target_type   text,
    target_id     uuid,
    ip            inet,
    metadata      jsonb       NOT NULL DEFAULT '{}'::jsonb,
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_logs_server_created ON audit_logs (server_id, created_at DESC);
CREATE INDEX idx_audit_logs_server_actor_created ON audit_logs (server_id, actor_user_id, created_at DESC);

-- 9. V2 tables (schema only)
CREATE TABLE schedules (
    id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id   uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    service_id  uuid        NOT NULL REFERENCES services(id) ON DELETE CASCADE,
    action      text        NOT NULL,
    cron_expr   text        NOT NULL,
    enabled     boolean     NOT NULL DEFAULT true,
    created_by  uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    next_run_at timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE backups (
    id             uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    server_id      uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    name           text        NOT NULL,
    source_path    text        NOT NULL,
    target         text        NOT NULL,
    retention_days int         NOT NULL CHECK (retention_days > 0),
    created_at     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE backup_runs (
    id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    backup_id   uuid        NOT NULL REFERENCES backups(id) ON DELETE CASCADE,
    status      text        NOT NULL,
    started_at  timestamptz NOT NULL,
    finished_at timestamptz,
    size_bytes  bigint,
    message     text,
    created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE ai_requests (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         uuid        NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    server_id       uuid        NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
    purpose         text        NOT NULL,
    prompt_redacted text        NOT NULL,
    response_text   text,
    model           text        NOT NULL,
    tokens_in       int         NOT NULL,
    tokens_out      int         NOT NULL,
    latency_ms      int         NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now()
);
