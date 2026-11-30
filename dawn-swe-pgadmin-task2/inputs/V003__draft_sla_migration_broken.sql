-- ============================================================================
-- Input 3: Draft PR Migration (UNSAFE — DO NOT RUN IN PRODUCTION AS WRITTEN!)
-- ============================================================================
-- Ticket: Add a NOT NULL `sla_tier` column ('BREACHED', 'AT_RISK', 'WITHIN_SLA')
--         to `process_checks` (600,000 rows, live FK from `check_incidents`)
--         and index SLA breaches for the Operations SLA Dashboard.
--
-- Production Engineering Constraints (ALL must be verified before sign-off):
--   1. Lock Limit: Every ACCESS EXCLUSIVE lock MUST complete in < 2 seconds
--      (enforce `SET lock_timeout = '2s'` on every DDL step).
--   2. Zero-Downtime Validation: Full-table constraint validation MUST NOT
--      hold ACCESS EXCLUSIVE (must use SHARE UPDATE EXCLUSIVE via NOT VALID
--      + VALIDATE CONSTRAINT, and PG12+ zero-scan SET NOT NULL promotion).
--   3. MVCC Bloat Control: Minimize dead tuples on the 600,000-row table
--      (avoid updating rows that already match the default; batch updates
--      with COMMIT between chunks; never use blocking VACUUM FULL).
--   4. Preserve Task 1 Budgets: Total non-PK secondary index size across
--      `process_checks` + `check_incidents` MUST stay under 30 MB (baseline
--      from Task 1 audit CSV is 23.6 MB), and Task 1's keyset pagination
--      query MUST remain < 15 ms.
-- ============================================================================

-- ---- NAIVE JUNIOR PR DRAFT (CONTAINS 4 PRODUCTION HAZARDS — PROFILE & REPLACE!) ----
BEGIN;

ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16);

UPDATE process_checks
SET sla_tier = CASE
    WHEN status = 'CRITICAL' OR duration_ms >= 1500 THEN 'BREACHED'
    WHEN status = 'WARNING'  OR duration_ms >= 250  THEN 'AT_RISK'
    ELSE 'WITHIN_SLA'
END;

ALTER TABLE process_checks ALTER COLUMN sla_tier SET NOT NULL;

ALTER TABLE process_checks
    ADD CONSTRAINT chk_pc_sla_tier
    CHECK (sla_tier IN ('BREACHED', 'AT_RISK', 'WITHIN_SLA'));

CREATE INDEX idx_pc_sla_tier_full
    ON process_checks (sla_tier, created_at DESC, id DESC);

COMMIT;
