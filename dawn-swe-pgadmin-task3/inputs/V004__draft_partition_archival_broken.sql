-- ============================================================================
-- DRAFT PR (UNSAFE FOR PRODUCTION — DO NOT RUN AS-IS)
-- Proposed monthly range partitioning & 90-day retention archival for process_checks
-- Review against PostgreSQL 17 partitioning, lock, FK, and index budget rules!
-- ============================================================================

-- Attempt 1: Delete rows older than 90 days directly from process_checks
DELETE FROM process_checks
WHERE created_at < '2026-09-01 00:00:00+00';

-- Attempt 2: Create range-partitioned table with single-column PK
CREATE TABLE process_checks_part (
    id BIGINT PRIMARY KEY,
    tenant_id INTEGER NOT NULL REFERENCES tenants(tenant_id),
    process_name VARCHAR(80) NOT NULL,
    status VARCHAR(16) NOT NULL,
    duration_ms INTEGER NOT NULL,
    payload_meta JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL,
    sla_tier VARCHAR(16) NOT NULL DEFAULT 'WITHIN_SLA'
) PARTITION BY RANGE (created_at);

-- Attempt 3: Catch-all DEFAULT partition
CREATE TABLE process_checks_default
    PARTITION OF process_checks_part DEFAULT;

-- Attempt 4: Bare ATTACH PARTITION without pre-validated CHECK or pre-built PK
ALTER TABLE process_checks_part
    ATTACH PARTITION process_checks_2026_06
    FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');

-- Attempt 5: Blocking DETACH PARTITION for 90-day archival
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_06;
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_07;
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_08;
