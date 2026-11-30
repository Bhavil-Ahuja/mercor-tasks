CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
ON process_checks(tenant_id, created_at DESC, id DESC);

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
  AND (created_at, id) < ('2026-11-11 08:04:38+00', 439418)
ORDER BY created_at DESC, id DESC
LIMIT 25;

CREATE INDEX CONCURRENTLY idx_pc_critical_partial
ON process_checks (created_at DESC, id DESC)
INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';

CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
ON check_incidents (check_id)
INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity = 'P1';

VACUUM ANALYZE process_checks;
VACUUM ANALYZE check_incidents;

EXPLAIN (ANALYZE, BUFFERS)
SELECT pc.tenant_id, pc.process_name, ci.incident_id, ci.assigned_team, pc.created_at
FROM check_incidents ci
JOIN process_checks pc ON pc.id = ci.check_id
WHERE ci.resolved_at IS NULL
  AND ci.severity = 'P1'
  AND pc.created_at >= '2026-10-29+00'
ORDER BY pc.created_at DESC
LIMIT 50;

DROP INDEX CONCURRENTLY idx_pc_created_at_only;
DROP INDEX CONCURRENTLY idx_pc_status_low_card;
DROP INDEX CONCURRENTLY idx_pc_tenant_redundant;