-- ============================================================================
-- PR #418: Monthly range partitioning and 90-day archival for process_checks
-- Target: process_monitor_db (PostgreSQL 17)
-- Author: backend-platform
-- ============================================================================

-- Step 1: Remove historical rows older than 90 days
DELETE FROM process_checks
WHERE created_at < '2026-09-01 00:00:00+00';

-- Step 2: Create range-partitioned table for process_checks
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

-- Step 3: Default fallback partition
CREATE TABLE process_checks_default
    PARTITION OF process_checks_part DEFAULT;

-- Step 4: Attach June 2026 historical partition
ALTER TABLE process_checks_part
    ATTACH PARTITION process_checks_2026_06
    FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');

-- Step 5: Detach June-August 2026 partitions for cold storage
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_06;
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_07;
ALTER TABLE process_checks_part
    DETACH PARTITION process_checks_2026_08;
