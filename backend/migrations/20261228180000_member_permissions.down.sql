-- Back to permissions by role, without giving anybody more than they have now:
-- a member falls back to the highest old role that their permissions cover.

-- "All services" becomes the services of today.
INSERT INTO service_permissions (server_member_id, service_id, can_start, can_stop, can_restart, can_logs)
SELECT sm.id, s.id,
       bool_or(p.code = 'service.start'), bool_or(p.code = 'service.stop'),
       bool_or(p.code = 'service.restart'), bool_or(p.code = 'logs.read')
FROM server_members sm
JOIN member_permissions mp ON mp.server_member_id = sm.id
JOIN permissions p ON p.id = mp.permission_id
JOIN services s ON s.server_id = sm.server_id
WHERE p.code IN ('service.start', 'service.stop', 'service.restart', 'logs.read')
GROUP BY sm.id, s.id
ON CONFLICT (server_member_id, service_id) DO UPDATE
SET can_start = service_permissions.can_start OR excluded.can_start,
    can_stop = service_permissions.can_stop OR excluded.can_stop,
    can_restart = service_permissions.can_restart OR excluded.can_restart,
    can_logs = service_permissions.can_logs OR excluded.can_logs;

UPDATE server_members sm
SET role_id = CASE
    WHEN (SELECT count(*) FROM member_permissions mp WHERE mp.server_member_id = sm.id) = 10
        THEN '00000000-0000-0000-0000-000000000002'::uuid
    WHEN EXISTS (SELECT 1 FROM member_permissions mp JOIN permissions p ON p.id = mp.permission_id
                 WHERE mp.server_member_id = sm.id AND p.code = 'alert.ack')
        THEN '00000000-0000-0000-0000-000000000003'::uuid
    ELSE '00000000-0000-0000-0000-000000000004'::uuid
END
WHERE sm.role_id <> '00000000-0000-0000-0000-000000000001';

DELETE FROM service_permissions sp
USING server_members sm
WHERE sm.id = sp.server_member_id AND sm.role_id <> '00000000-0000-0000-0000-000000000003';

DELETE FROM role_permissions rp
USING permissions p
WHERE p.id = rp.permission_id
  AND rp.role_id = '00000000-0000-0000-0000-000000000003'
  AND p.code IN ('service.start', 'service.stop', 'service.restart', 'logs.read');

INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000002', id
FROM permissions
WHERE code IN ('backup.run', 'ai.summary');

DROP TABLE member_permissions;
