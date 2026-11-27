-- ============================================================================
-- Input 2: Production Slow-Query Capture (Process Monitor API)
-- ============================================================================
-- Engineering Constraints (must ALL be satisfied before sign-off):
--   1. Latency SLA: All 3 endpoint queries < 15 ms execution time (warm cache).
--   2. Storage / Write-Amplification Budget: Total non-PK secondary index size
--      across process_checks + check_incidents must stay under 30 MB.
--   3. Zero-Downtime Rollout: Production traffic is live; index creation and
--      legacy index removal must use CONCURRENTLY (no blocking table locks).
--   4. Workload Note: process_checks is an append-only event log (no parent
--      DELETEs on process_checks in OLTP traffic).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- QUERY 1: Deep-Page Tenant Pagination (GET /api/process-checks?tenantId=1&page=1000&size=25)
-- Problem: Enterprise tenant 1 owns 45% of all checks; OFFSET 25000 degrades linearly.
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
ORDER BY created_at DESC, id DESC
LIMIT 25 OFFSET 25000;

-- ----------------------------------------------------------------------------
-- QUERY 2: Rare-Status Alert Feed (GET /api/process-checks/alerts?status=CRITICAL)
-- Problem: status='CRITICAL' is only 1.5% of rows; legacy idx_pc_status_low_card
--          bloats all 94% OK writes and still requires random heap fetches + sort.
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, duration_ms, created_at
FROM process_checks
WHERE status = 'CRITICAL'
  AND created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
ORDER BY created_at DESC, id DESC
LIMIT 50;

-- ----------------------------------------------------------------------------
-- QUERY 3: Open P1 Incident Dashboard (GET /api/incidents/open?severity=P1&days=30)
-- Problem: Non-SARGable DATE_TRUNC wraps pc.created_at + no selective index on
--          open P1 incidents in check_incidents.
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
