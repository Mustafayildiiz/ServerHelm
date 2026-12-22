-- Fixed roles, 15 permissions, and RBAC matrix.
-- Source of truth: docs/04-veritabani.md and docs/06-kimlik-ve-yetki.md
-- Note: Operator's per-service cells (service.start/stop/restart, logs.read) are
-- intentionally NOT inserted into role_permissions; they live in service_permissions.

INSERT INTO roles (id, name, description) VALUES
    ('00000000-0000-0000-0000-000000000001', 'owner',    'Full control over the server'),
    ('00000000-0000-0000-0000-000000000002', 'admin',    'Server administration except server settings/pairing/agent revocation'),
    ('00000000-0000-0000-0000-000000000003', 'operator', 'View server/services, acknowledge alerts, and per-service actions granted explicitly'),
    ('00000000-0000-0000-0000-000000000004', 'viewer',   'Read-only access to server and services');

INSERT INTO permissions (code, description) VALUES
    ('server.view',     'View server, metrics, and alerts'),
    ('server.manage',   'Edit, delete, pair server and revoke agent'),
    ('service.view',    'List services and view status'),
    ('service.start',   'Start a service'),
    ('service.stop',    'Stop a service'),
    ('service.restart', 'Restart a service'),
    ('logs.read',       'Request service logs'),
    ('command.history', 'View full command history'),
    ('member.manage',   'Manage members, roles, service permissions, and invites'),
    ('alert.manage',    'Manage alert rules'),
    ('alert.ack',       'Acknowledge and resolve alerts'),
    ('report.view',     'View reports'),
    ('audit.read',      'Read audit logs'),
    ('backup.run',      'Run backups (V2)'),
    ('ai.summary',      'Generate AI summaries (V2)');

-- owner: all 15 permissions
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000001', id FROM permissions;

-- admin: all except server.manage (14 permissions)
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000002', id
FROM permissions
WHERE code <> 'server.manage';

-- operator: server.view, service.view, alert.ack (3 permissions)
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000003', id
FROM permissions
WHERE code IN ('server.view', 'service.view', 'alert.ack');

-- viewer: server.view, service.view (2 permissions)
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000004', id
FROM permissions
WHERE code IN ('server.view', 'service.view');
