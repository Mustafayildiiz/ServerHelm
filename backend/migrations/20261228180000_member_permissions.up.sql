-- Permissions move from the role to the member; a role becomes a preset.
-- The order matters, see docs/04-veritabani.md. Nobody's rights change here.

CREATE TABLE member_permissions (
    server_member_id uuid NOT NULL REFERENCES server_members(id) ON DELETE CASCADE,
    permission_id    uuid NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    PRIMARY KEY (server_member_id, permission_id)
);

-- 1. Rows of members who are no operators had no effect, and would get one now.
--    Neither do rows without any flag.
DELETE FROM service_permissions sp
USING server_members sm
WHERE sm.id = sp.server_member_id
  AND (sm.role_id <> '00000000-0000-0000-0000-000000000003'
       OR NOT (sp.can_start OR sp.can_stop OR sp.can_restart OR sp.can_logs));

-- 2. Every member except the owner keeps what the role gave them until today.
INSERT INTO member_permissions (server_member_id, permission_id)
SELECT sm.id, rp.permission_id
FROM server_members sm
JOIN role_permissions rp ON rp.role_id = sm.role_id
JOIN permissions p ON p.id = rp.permission_id
WHERE sm.role_id <> '00000000-0000-0000-0000-000000000001'
  AND p.code IN ('service.start', 'service.stop', 'service.restart', 'logs.read', 'alert.ack',
                 'alert.manage', 'command.history', 'report.view', 'audit.read', 'member.manage');

-- 3. Only now the operator preset covers every service.
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000003', id
FROM permissions
WHERE code IN ('service.start', 'service.stop', 'service.restart', 'logs.read');

-- Until V2 only the owner has its permissions.
DELETE FROM role_permissions rp
USING permissions p
WHERE p.id = rp.permission_id
  AND rp.role_id = '00000000-0000-0000-0000-000000000002'
  AND p.code IN ('backup.run', 'ai.summary');

-- 4. These invites were made when an operator started without any service.
UPDATE invite_links
SET revoked_at = now()
WHERE role_id = '00000000-0000-0000-0000-000000000003'
  AND revoked_at IS NULL AND expires_at > now() AND used_count < max_uses;
