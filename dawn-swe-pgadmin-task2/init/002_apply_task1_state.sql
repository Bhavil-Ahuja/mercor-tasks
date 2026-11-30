-- ============================================================================
-- Post-Task-1 Starting State for Task 2 (applies Task 1 V002 index state)
-- Leaves process_monitor_db in the exact verified state produced by Task 1:
--   * 3 optimized indexes: idx_pc_tenant_created_id (23 MB),
--     idx_pc_critical_partial (576 kB), idx_ci_open_p1_partial (32 kB)
--   * All 3 legacy indexes removed; VACUUM ANALYZE complete.
-- ============================================================================

CREATE INDEX idx_pc_tenant_created_id
    ON process_checks (tenant_id, created_at DESC, id DESC);

CREATE INDEX idx_pc_critical_partial
    ON process_checks (created_at DESC, id DESC)
    INCLUDE (tenant_id, process_name, duration_ms)
    WHERE status = 'CRITICAL';

CREATE INDEX idx_ci_open_p1_partial
    ON check_incidents (check_id)
    INCLUDE (incident_id, assigned_team)
    WHERE resolved_at IS NULL AND severity = 'P1';

DROP INDEX IF EXISTS idx_pc_created_at_only;
DROP INDEX IF EXISTS idx_pc_status_low_card;
DROP INDEX IF EXISTS idx_pc_tenant_redundant;

VACUUM ANALYZE process_checks;
VACUUM ANALYZE check_incidents;
