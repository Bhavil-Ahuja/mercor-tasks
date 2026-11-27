-- ============================================================================
-- Input 1: Brownfield PostgreSQL Schema & Deterministic Seed (600k+ rows)
-- Database: process_monitor_db (Process Monitoring Platform — Brownfield)
-- ============================================================================
-- Realistic brownfield state:
--   * 50 tenants (Tenant 1 = ENTERPRISE owning 45% of all process checks)
--   * 600,000 process_checks rows (94% OK, 4.5% WARNING, 1.5% CRITICAL = 9,000)
--   * 120,000 check_incidents rows (~2.7% open, ~190 open P1 incidents)
--   * 3 legacy anti-pattern / redundant indexes on process_checks
--   * Missing FK/partial index support on check_incidents
-- ============================================================================

DROP TABLE IF EXISTS check_incidents;
DROP TABLE IF EXISTS process_checks;
DROP TABLE IF EXISTS tenants;

CREATE TABLE tenants (
    tenant_id   INT PRIMARY KEY,
    tenant_code VARCHAR(24) NOT NULL UNIQUE,
    tier        VARCHAR(16) NOT NULL,
    region      VARCHAR(16) NOT NULL
);

CREATE TABLE process_checks (
    id           BIGSERIAL PRIMARY KEY,
    tenant_id    INT         NOT NULL REFERENCES tenants(tenant_id),
    process_name VARCHAR(80) NOT NULL,
    status       VARCHAR(16) NOT NULL,
    duration_ms  INT         NOT NULL,
    payload_meta JSONB       NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL
);

CREATE TABLE check_incidents (
    incident_id   BIGSERIAL PRIMARY KEY,
    check_id      BIGINT      NOT NULL REFERENCES process_checks(id),
    severity      VARCHAR(16) NOT NULL,
    resolved_at   TIMESTAMPTZ NULL,
    assigned_team VARCHAR(40) NOT NULL
);

-- 1. Seed 50 tenants
INSERT INTO tenants (tenant_id, tenant_code, tier, region)
SELECT
    gs,
    'TENANT-' || LPAD(gs::text, 3, '0'),
    CASE
        WHEN gs <= 5  THEN 'ENTERPRISE'
        WHEN gs <= 20 THEN 'GROWTH'
        ELSE 'STARTER'
    END,
    CASE (gs % 4)
        WHEN 0 THEN 'US-EAST'
        WHEN 1 THEN 'EU-WEST'
        WHEN 2 THEN 'AP-SOUTH'
        ELSE 'US-WEST'
    END
FROM generate_series(1, 50) AS gs;

-- 2. Seed 600,000 process_checks rows with realistic enterprise & status skew
--    Timestamps deterministically scattered across 180 days up to 2026-11-28 UTC
--    (low physical correlation on created_at, mimicking a real brownfield heap).
INSERT INTO process_checks (
    tenant_id,
    process_name,
    status,
    duration_ms,
    payload_meta,
    created_at
)
SELECT
    CASE WHEN (gs % 100) < 45 THEN 1 ELSE 2 + (gs % 49) END,
    CASE (gs % 6)
        WHEN 0 THEN 'invoice-reconcile'
        WHEN 1 THEN 'payment-settlement'
        WHEN 2 THEN 'kyc-screening'
        WHEN 3 THEN 'ledger-export'
        WHEN 4 THEN 'webhook-dispatch'
        ELSE 'sla-heartbeat'
    END,
    CASE
        WHEN (gs % 200) < 3  THEN 'CRITICAL'
        WHEN (gs % 200) < 12 THEN 'WARNING'
        ELSE 'OK'
    END,
    CASE
        WHEN (gs % 200) < 3  THEN 2500 + (gs % 4000)
        WHEN (gs % 200) < 12 THEN 600  + (gs % 1200)
        ELSE 20 + (gs % 300)
    END,
    jsonb_build_object(
        'worker',      'pod-' || (gs % 12),
        'retry_count', (gs % 3),
        'region_code', CASE (gs % 4)
                           WHEN 0 THEN 'us-east-1'
                           WHEN 1 THEN 'eu-west-1'
                           WHEN 2 THEN 'ap-south-1'
                           ELSE 'us-west-2'
                       END
    ),
    TIMESTAMPTZ '2026-11-28 00:00:00+00'
        - (((gs::bigint * 104729) % 15552000) * INTERVAL '1 second')
FROM generate_series(1, 600000) AS gs;

-- 3. Seed 120,000 check_incidents (~2.7% open, ~190 open P1 rows)
INSERT INTO check_incidents (
    check_id,
    severity,
    resolved_at,
    assigned_team
)
SELECT
    (gs::bigint * 5),
    CASE
        WHEN (gs % 17) = 0 THEN 'P1'
        WHEN (gs % 17) < 5 THEN 'P2'
        ELSE 'P3'
    END,
    CASE
        WHEN (gs % 37) = 0 THEN NULL
        ELSE TIMESTAMPTZ '2026-11-28 00:00:00+00'
             - (((gs::bigint * 7919) % 15552000) * INTERVAL '1 second')
    END,
    CASE (gs % 5)
        WHEN 0 THEN 'payments-sre'
        WHEN 1 THEN 'core-platform'
        WHEN 2 THEN 'ledger-ops'
        WHEN 3 THEN 'risk-eng'
        ELSE 'integrations'
    END
FROM generate_series(1, 120000) AS gs;

-- 4. Legacy brownfield anti-pattern indexes (bloating writes & storage)
CREATE INDEX idx_pc_created_at_only  ON process_checks (created_at);
CREATE INDEX idx_pc_status_low_card  ON process_checks (status);
CREATE INDEX idx_pc_tenant_redundant ON process_checks (tenant_id);

-- Update planner statistics so baseline EXPLAIN (ANALYZE, BUFFERS) is realistic
VACUUM ANALYZE tenants;
VACUUM ANALYZE process_checks;
VACUUM ANALYZE check_incidents;
