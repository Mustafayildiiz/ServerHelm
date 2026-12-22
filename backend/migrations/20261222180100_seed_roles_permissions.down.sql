DELETE FROM role_permissions
WHERE role_id IN (
    '00000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000002',
    '00000000-0000-0000-0000-000000000003',
    '00000000-0000-0000-0000-000000000004'
);

DELETE FROM permissions
WHERE code IN (
    'server.view', 'server.manage', 'service.view', 'service.start',
    'service.stop', 'service.restart', 'logs.read', 'command.history',
    'member.manage', 'alert.manage', 'alert.ack', 'report.view',
    'audit.read', 'backup.run', 'ai.summary'
);

DELETE FROM roles
WHERE id IN (
    '00000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000002',
    '00000000-0000-0000-0000-000000000003',
    '00000000-0000-0000-0000-000000000004'
);
