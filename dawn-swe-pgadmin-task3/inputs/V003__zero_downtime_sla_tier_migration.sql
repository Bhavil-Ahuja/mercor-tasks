SET lock_timeout='2s';
ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';

CREATE OR REPLACE PROCEDURE backfill_sla_tier(p_batch INT) LANGUAGE plpgsql AS $$
DECLARE v_id BIGINT :=1; v_max BIGINT;
BEGIN
	SELECT MAX(id) INTO v_max FROM process_checks;
WHILE v_id <= v_max LOOP
UPDATE process_checks
SET sla_tier = CASE WHEN status = 'CRITICAL' OR duration_ms >= 1500 THEN 'BREACHED' ELSE 'AT_RISK' END
WHERE id BETWEEN v_id and v_id + p_batch - 1 AND (status<>'OK' OR duration_ms >= 250);
COMMIT;
v_id := v_id + p_batch;
END LOOP;
END; $$;

CALL backfill_sla_tier(25000);

SET lock_timeout = '2s';
ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_nn CHECK (sla_tier IS NOT NULL) NOT VALID;
ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_vals CHECK (sla_tier IN ('BREACHED', 'AT_RISK', 'WITHIN_SLA')) NOT VALID;

BEGIN;
ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_nn;
SELECT mode, granted FROM pg_locks WHERE pid = pg_backend_pid() AND relation = 'process_checks'::regclass;
COMMIT;

ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_vals;
SET lock_timeout = '2s';
ALTER TABLE process_checks ALTER COLUMN sla_tier SET NOT NULL;
ALTER TABLE process_checks DROP CONSTRAINT chk_pc_sla_nn;

CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial
ON process_checks (created_at DESC, id DESC)
INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier = 'BREACHED';

VACUUM ANALYZE process_checks;

REINDEX INDEX CONCURRENTLY idx_pc_tenant_created_id;
REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;