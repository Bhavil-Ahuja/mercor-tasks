-- ============================================================================
-- Input 2: Production Slow-Query Capture (Process Monitor API)
-- ============================================================================
-- Operational Requirements:
--   1. Latency SLA: All 3 endpoint queries < 15 ms execution time (warm cache).
--   2. Storage Budget: Total non-PK secondary index size across process_checks
--      and check_incidents must stay under 30 MB.
--   3. Rollout Requirement: Production traffic is live (no blocking table locks).
--   4. Workload Note: process_checks is an append-only event log (no parent
--      DELETEs on process_checks in OLTP traffic).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- QUERY 1: GET /api/process-checks?tenantId=1&page=1000&size=25
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
ORDER BY created_at DESC, id DESC
LIMIT 25 OFFSET 25000;

-- ----------------------------------------------------------------------------
-- QUERY 2: GET /api/process-checks/alerts?status=CRITICAL
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, duration_ms, created_at
FROM process_checks
WHERE status = 'CRITICAL'
  AND created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
ORDER BY created_at DESC, id DESC
LIMIT 50;

-- ----------------------------------------------------------------------------
-- QUERY 3: GET /api/incidents/open?severity=P1&days=30
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT pc.tenant_id, pc.process_name, ci.incident_id, ci.assigned_team, pc.created_at
FROM check_incidents ci
JOIN process_checks pc ON pc.id = ci.check_id
WHERE ci.resolved_at IS NULL
  AND ci.severity = 'P1'
  AND DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'
ORDER BY pc.created_at DESC
LIMIT 50;
