-- ============================================================================
-- Post-Task-2 Starting State for Task 3 (applies Task 2 V003 migration state)
-- Leaves process_monitor_db in the exact verified state produced by Task 2:
--   * sla_tier VARCHAR(16) NOT NULL DEFAULT 'WITHIN_SLA' backfilled across 600k rows
--   * CHECK constraint chk_pc_sla_vals validated on sla_tier
--   * 4 optimized non-PK indexes (~24.65 MB total, 0 dead tuples):
--       idx_pc_tenant_created_id (23 MB), idx_pc_sla_breached_partial (848 kB),
--       idx_pc_critical_partial (576 kB), idx_ci_open_p1_partial (32 kB)
-- ============================================================================

ALTER TABLE process_checks
    ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';

UPDATE process_checks
SET sla_tier = CASE
    WHEN status = 'CRITICAL' OR duration_ms >= 1500 THEN 'BREACHED'
    ELSE 'AT_RISK'
END
WHERE status <> 'OK' OR duration_ms >= 250;

ALTER TABLE process_checks
    ALTER COLUMN sla_tier SET NOT NULL;

ALTER TABLE process_checks
    ADD CONSTRAINT chk_pc_sla_vals
    CHECK (sla_tier IN ('BREACHED', 'AT_RISK', 'WITHIN_SLA'));

CREATE INDEX idx_pc_sla_breached_partial
    ON process_checks (created_at DESC, id DESC)
    INCLUDE (tenant_id, process_name, duration_ms)
    WHERE sla_tier = 'BREACHED';

VACUUM FULL process_checks;
ANALYZE process_checks;
REINDEX INDEX idx_pc_tenant_created_id;
REINDEX INDEX idx_pc_critical_partial;
