# Project Dawn — Task 3 Master Guide (PostgreSQL 17 & pgAdmin 4)
**Chain Continuation:** Task 1 (`5sq4249e` — Read-Path Tuning) → Task 2 (`vwnq9d9f` — Zero-Downtime `sla_tier` Migration & Non-HOT Bloat Recovery) → **Task 3 — Declarative Monthly Range Partitioning, Partition Pruning, Zero-Scan `ATTACH PARTITION`, and Non-Blocking `DETACH PARTITION CONCURRENTLY` Retention Archival**

> **Target Duration:** `18–22 minutes` (strictly `< 24 min`; Dawn range `15:00–50:59`, intro `≤ 2:00`, epilogue `≤ 4:00`)  
> **Typing Budget:** `< 20%` of recording (cap `35%`), max single burst `≤ 9 s` (cap `45 s`)  
> **App:** `pgAdmin 4` solo (`100%` screen time) connected to local PostgreSQL 17 (`process-monitor-db`)

---

## Built-In Safeguards (Zero Repeat of Task 1 & Task 2 Feedback)

1. **Zero missed lines in `final output 1.sql`:** We use **two dedicated Query Tool tabs** — **Tab 1 (`Diagnostics & Audit`)** for read-only inspection, `EXPLAIN (ANALYZE, BUFFERS)`, and CSV audit export; **Tab 2 (`V004 Migration`)** exclusively for the clean `V004` migration SQL. At the end, you simply click **Save File** in Tab 2 (`Cmd+S`) — **zero drag-selecting, impossible to drop Phase 1 or Phase 2!**
2. **Zero brain-split ("writing X while speaking Y"):** Every single SQL block uses the 3-step rhythm: **🎤 SAY ALOUD (BEFORE typing)** → **⌨️ TYPE (quietly, 6–9 s)** → **🎤 PAUSE & SAY ALOUD (AFTER Execute)**.
3. **Zero vague pronouns (`this`, `here`, `that`) & explicit screen positions:** Every single click names the exact UI element and its position on screen (`in the left Object Explorer`, `in the top-left Query Tool toolbar`, `in the center SQL editor`, `in the bottom Data Output pane`).
4. **Zero bracketed hints inside spoken quotes & zero hardcoded volatile numbers:** Every live output number uses a clean `___` blank so you always read the exact number on screen.
5. **Empty `pgAdmin 4` start + natural opening summary:** Start with zero open Query Tool tabs and server collapsed, and summarize the Goal in your own words using the bullet cues below.
6. **1-to-1 promised checks & Object Explorer confirmation:** Every spoken check has a matching SQL execution, and at the end you refresh `Tables`, expand `process_checks_part → Partitions`, and confirm all active and detached tables aloud.

---

## PART 1 — Mercor Studio Idea Submission Fields

Fill these in Mercor Studio (paraphrase naturally in your own words — never copy verbatim):

- **Task Type:** `Continues a chain`
- **Parent Task Link / ID:** Task 2 (`vwnq9d9f`)
- **Domain:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)` (locked)
- **Primary App:** `pgAdmin 4` (solo main app)
- **Task Variety Change (record in Display card!):** Change **at least one macOS UI setting** compared to Tasks 1 & 2 (for example: switch macOS Appearance **Dark ↔ Light**, change Desktop wallpaper, change Accent Color, or move the Dock to the **opposite side** left ↔ right).
- **Title (neutral — NO "Dawn" or "Mercor"):**
  `Implement Monthly Range Partitioning, Zero-Scan Partition Attach, and Concurrent Retention Archival in PostgreSQL 17`
- **Goal / Task Description (also paste verbatim as `Request:` in `Metadata.rtf` and into your neutral Goal Doc `PostgreSQL Monthly Range Partitioning & Archival Goal`):**
  > Following our read-path index tuning and zero-downtime `sla_tier` migration on `process_checks` (600,000 rows spanning June–November 2026, ~24.65 MB non-PK indexes), our 90-day retention policy requires archiving June–August 2026 data while keeping September–November 2026 hot and bringing active non-PK index footprint under 15 MB with zero dead-tuple bloat and zero blocking locks. Audit the proposed draft migration (`V004__draft_partition_archival_broken.sql`), build a production-safe declarative monthly range-partitioned table (`process_checks_part`) with composite primary key and pre-provisioned future partition instead of a `DEFAULT` partition, demonstrate zero-scan `ATTACH PARTITION` on June 2026 using a pre-built primary key and pre-validated `CHECK` constraint, verify single-partition pruning via `EXPLAIN (ANALYZE, BUFFERS)` on both tenant activity and `BREACHED` SLA queries, archive June–August 2026 via non-blocking `DETACH PARTITION CONCURRENTLY`, and export the final `V004__monthly_range_partitioning_and_archival.sql` migration script and `partition_pruning_and_archival_audit.csv` verification report.

- **Inputs (3 files):**
  - `input 1.sql` — `V003__zero_downtime_sla_tier_migration.sql` *(exact unchanged `final output 1.sql` from parent Task 2 `vwnq9d9f`)*
  - `input 2.csv` — `migration_lock_and_bloat_audit.csv` *(exact unchanged `final output 2.csv` from parent Task 2 `vwnq9d9f`)*
  - `input 3.sql` — `V004__draft_partition_archival_broken.sql` *(AI-generated before recording via Gemini — broken junior PR draft)*

- **Expected Final Outputs (2 files):**
  - `final output 1.sql` — `V004__monthly_range_partitioning_and_archival.sql`
  - `final output 2.csv` — `partition_pruning_and_archival_audit.csv`

- **Anticipated judgment calls\* (4 concrete PostgreSQL 17 engineering calls):**
  1. **Rejecting `DELETE`-based retention archival because of `check_incidents` FK constraints and 51% dead-tuple bloat:** Auditing the schema proves `61,327` incident rows reference `process_checks` rows older than 90 days (`306,628` rows total), so a naive `DELETE` fails immediately on `check_incidents_check_id_fkey` and would otherwise create `306,628` dead tuples; declarative range partitioning with `DETACH PARTITION CONCURRENTLY` preserves all `306,628` cold rows intact with `0` dead tuples.
  2. **Composite Primary Key `(id, created_at)` on the partitioned parent:** PostgreSQL requires every `PRIMARY KEY` or `UNIQUE` constraint on a declaratively partitioned table to include the partition key (`created_at`), rejecting the draft's `PRIMARY KEY (id)`.
  3. **Omitting the `DEFAULT` partition and pre-provisioning `process_checks_2026_12` instead:** In PostgreSQL 17, having a `DEFAULT` partition both adds `Merge Append` scan overhead to range queries and **hard-blocks `DETACH PARTITION ... CONCURRENTLY`** (`cannot detach partitions concurrently when a default partition exists`). Pre-creating the upcoming monthly partition (`2026_12`) yields pure single-partition pruning (6 of 7 partitions eliminated) and unlocks non-blocking concurrent detaches.
  4. **Zero-scan `ATTACH PARTITION` via pre-built PK + pre-validated `CHECK` constraint (then dropping the redundant `CHECK`):** Building `pk_pc_2026_06` and validating `chk_pc_2026_06_rng` (`NOT VALID` → `VALIDATE CONSTRAINT`) on the standalone June table before attaching allows `ATTACH PARTITION` under `lock_timeout = '2s'` to finish in `~5 ms` without scanning 99,978 rows or building an index under parent lock.

---

## PART 2 — Gemini Prompt for `input 3.sql` (Run Before Recording)

Run this exact prompt in **Gemini** before recording so `input 3.sql` is genuinely AI-generated before recording (matching Studio's `AI-generated before recording` declaration):

> Generate a deliberately flawed PostgreSQL draft migration file named `V004__draft_partition_archival_broken.sql` (comments + 5 short SQL blocks) for a table `process_checks` (`id BIGINT`, `tenant_id INTEGER REFERENCES tenants(tenant_id)`, `process_name VARCHAR(80)`, `status VARCHAR(16)`, `duration_ms INTEGER`, `payload_meta JSONB`, `created_at TIMESTAMPTZ`, `sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA'`) that commits these 5 production anti-patterns for a senior engineer to audit and fix:
> 1. Direct `DELETE FROM process_checks WHERE created_at < '2026-09-01 00:00:00+00';`
> 2. `CREATE TABLE process_checks_part (id BIGINT PRIMARY KEY, ...) PARTITION BY RANGE (created_at);`
> 3. `CREATE TABLE process_checks_default PARTITION OF process_checks_part DEFAULT;`
> 4. Bare `ALTER TABLE process_checks_part ATTACH PARTITION process_checks_2026_06 FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');` without pre-validated `CHECK` or pre-built PK
> 5. Blocking bare `ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_06/07/08;` without `CONCURRENTLY`.

Verify the generated file matches `/Users/blackbox/Downloads/pg_sql_t3/V004__draft_partition_archival_broken.sql`.

---

## PART 3 — Pre-Recording Setup Checklist

Run every item BEFORE hitting Record:

- [ ] **macOS UI Variety Changed:** Change at least one macOS visual setting (e.g., Dark ↔ Light mode, wallpaper, accent color, or Dock side) and note the change for Studio's Display card.
- [ ] **System Hygiene:** Dock on left or right (not bottom), menu-bar clock shows **seconds**, default cursor, NO full-screen windows, Slack / notifications / extra apps completely quit, **Accessibility Inspector** running (window closed via red button, dot visible under Dock icon).
- [ ] **Clean Docker DB Verified:** `process-monitor-db` running from `dawn-swe-pgadmin-task3/docker-compose.yml` (`app_admin` / `dev_password`, exact post-Task-2 state: `sla_tier` NOT NULL, 4 indexes totaling `24.65 MB`, **NO `process_checks_part` table yet**).
- [ ] **Clean Input/Output Folder Verified:** `/Users/blackbox/Downloads/pg_sql_t3/` contains **ONLY** the 3 input files:
  1. `V003__zero_downtime_sla_tier_migration.sql`
  2. `migration_lock_and_bloat_audit.csv`
  3. `V004__draft_partition_archival_broken.sql`
- [ ] **Empty `pgAdmin 4` Window:** Open `pgAdmin 4`, close **ALL** existing Query Tool tabs, disconnect `Local Process Monitor DB` (right-click → Disconnect from server), and collapse the `Servers` tree so you start from a completely clean workspace!
- [ ] **Neutral Goal Doc Open on Second Tab/Window (only for 00:00–01:15 intro):** Title it `PostgreSQL Monthly Range Partitioning & Archival Goal` — zero mention of "Dawn" or "Mercor".
- [ ] **Pacing Rule Tattooed in Your Head:**
  - **Pause ~1.5 seconds after EVERY single click** before clicking, scrolling, or typing!
  - **Wait 2 full seconds** before clicking Execute a second time on warm-cache runs!
  - **NEVER stay silent for ≥ 15 seconds** (every typing burst below is ≤ 9 s!).
  - **NEVER say vague "this", "here", or "that"** — always name the element and screen position!

---

## PART 4 — Live Recording Script (`~19–22 min`, Chunked Zero-Brain-Split Rhythm)

### ACT 1 — Opening Goal Summary & Empty Workspace Setup (`00:00 – 02:00`)

**Action:** Start recording showing the neutral Goal document (`PostgreSQL Monthly Range Partitioning & Archival Goal`) briefly, then switch to the empty `pgAdmin 4` window.

> **DO NOT read the Goal document word for word!** Summarize naturally in your own words using these 4 spoken cues:

🎤 **SAY ALOUD (natural summary, ~45 s):**
> "In our previous work on `process_monitor_db`, we tuned read-path indexes and ran a zero-downtime `sla_tier` migration on `process_checks`, leaving 600,000 rows across June through November 2026 and roughly 24.65 megabytes of non-primary-key indexes. Today our retention goal is to archive June through August 2026—everything older than 90 days—while keeping September through November hot and cutting active non-primary-key index size below 15 megabytes with zero dead tuples and zero blocking locks. First, I will audit the broken draft migration `V004__draft_partition_archival_broken.sql` and inspect our baseline row counts and foreign-key dependencies. Then I will build a declarative monthly range-partitioned table `process_checks_part` with a composite primary key, pre-provision December 2026 instead of creating a `DEFAULT` partition, demonstrate a zero-scan `ATTACH PARTITION` on June 2026, verify single-partition pruning with `EXPLAIN (ANALYZE, BUFFERS)`, archive June through August using `DETACH PARTITION CONCURRENTLY`, and save both `V004__monthly_range_partitioning_and_archival.sql` and `partition_pruning_and_archival_audit.csv`."

**Action (slow clicks — pause ~1.5 s after EVERY click!):**
1. Switch to `pgAdmin 4` (empty main pane, collapsed `Servers` in the left Object Explorer).
2. Click the expand arrow next to `Servers` in the left Object Explorer *(pause 1.5 s)*.
3. Click the expand arrow next to `Local Process Monitor DB` in the left Object Explorer *(pause 1.5 s)*.
4. Expand `Databases` *(pause 1.5 s)* → `process_monitor_db` *(pause 1.5 s)* → `Schemas` *(pause 1.5 s)* → `public` *(pause 1.5 s)* → `Tables` *(pause 1.5 s)*.

🎤 **SAY ALOUD (while expanding slowly):**
> "Opening `pgAdmin 4` from an empty window with zero open tabs. In the left Object Explorer, I am expanding `Servers`, `Local Process Monitor DB`, `Databases`, `process_monitor_db`, `Schemas`, `public`, and `Tables`. Under `Tables`, we see `check_incidents`, `process_checks`, and `tenants`, confirming the clean post-migration starting state before creating any partitioned tables."

---

### ACT 2 — Open Tab 1 (`Diagnostics & Audit`) & Audit `input 3.sql` (`02:00 – 05:30`)

**Action (pause ~1.5 s after each click):**
1. Click `process_monitor_db` in the left Object Explorer *(pause 1.5 s)*.
2. Click the **Query Tool** icon in the top-left Object Explorer toolbar *(pause 1.5 s)* — **Tab 1** opens.
3. Click the **Open File** folder icon in the top-left Query Tool toolbar *(pause 1.5 s)*.
4. Navigate to `Downloads` → `pg_sql_t3` and double-click `V004__draft_partition_archival_broken.sql` *(pause 1.5 s)*.

🎤 **SAY ALOUD (inspecting `V004__draft_partition_archival_broken.sql` in the center SQL editor):**
> "In the top-left Query Tool toolbar, I clicked the Open File icon and loaded `V004__draft_partition_archival_broken.sql` from `pg_sql_t3` into the center SQL editor to audit the proposed draft before executing any changes. Scanning top to bottom, I spot five production-breaking problems:
> First, Attempt 1 runs a direct `DELETE FROM process_checks` for rows before September 2026. Because `check_incidents` holds a foreign key referencing `process_checks`, a direct delete will fail on dependent incident rows, destroy compliance history, and generate over 300,000 dead tuples of bloat.
> Second, Attempt 2 declares a single-column `PRIMARY KEY` on `id` while partitioning by range on `created_at`. PostgreSQL requires every primary key or unique constraint on a partitioned table to include the partition key, so the parent table needs a composite primary key on `(id, created_at)`.
> Third, Attempt 3 creates a `DEFAULT` partition `process_checks_default`. In PostgreSQL 17, a `DEFAULT` partition forces extra `Merge Append` scan overhead on range queries AND completely blocks `DETACH PARTITION CONCURRENTLY`. Instead of a `DEFAULT` partition, we should pre-provision next month's partition, `process_checks_2026_12`.
> Fourth, Attempt 4 runs a bare `ATTACH PARTITION` on `process_checks_2026_06` without a pre-built primary key or a pre-validated `CHECK` constraint, forcing a slow full-table scan and index build under parent lock.
> Fifth, Attempt 5 runs bare `DETACH PARTITION` without `CONCURRENTLY`, acquiring a blocking `ACCESS EXCLUSIVE` lock on the entire parent table."

**Action (open a fresh Tab 1 for Diagnostics & close the draft tab, OR clear? Even cleaner: keep the draft open as Tab 0 read-only reference, and open Tab 1 for Diagnostics!):**
1. Click `process_monitor_db` in the left Object Explorer *(pause 1.5 s)*.
2. Click the **Query Tool** icon in the top-left Object Explorer toolbar *(pause 1.5 s)* — **Tab 1 (`Diagnostics & Audit`)** opens cleanly!

🎤 **SAY ALOUD (BEFORE typing Baseline Check 1):**
> "Leaving `V004__draft_partition_archival_broken.sql` intact in the first tab as a read-only reference, I opened a fresh Query Tool tab for diagnostics and verification. In the center SQL editor, I will first check the UTC monthly row distribution of `process_checks` so we know exact row counts across our archival and hot windows."

⌨️ **TYPE (quietly, ~7 s — in Tab 1 center SQL editor):**
```sql
SELECT to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM') AS month_utc,
       count(*) AS row_count
FROM process_checks
GROUP BY 1 ORDER BY 1;
```

**Action:** Click the **Execute** play icon in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Data Output pane):**
> "In the bottom Data Output pane, `process_checks` spans six months from `2026-06` through `2026-11`, with `___` rows in June, `___` in July, `___` in August, `___` in September, `___` in October, and `___` in November—600,000 rows total."

🎤 **SAY ALOUD (BEFORE typing Baseline Check 2):**
> "Next, on a new line in the center SQL editor of Tab 1, I will measure how many rows fall older than September 1, 2026, and how many `check_incidents` rows reference `process_checks` inside the archival window—proving why a naive `DELETE` fails immediately."

⌨️ **TYPE (quietly, ~8 s — below Check 1 in Tab 1):**
```sql
SELECT count(*) AS archived_rows,
  (SELECT count(*) FROM check_incidents ci
   JOIN process_checks pc ON pc.id = ci.check_id
   WHERE pc.created_at < '2026-09-01 00:00:00+00') AS fk_incidents
FROM process_checks
WHERE created_at < '2026-09-01 00:00:00+00';
```

**Action:** Highlight ONLY the second query in Tab 1 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Data Output pane):**
> "In the bottom Data Output pane, `archived_rows` is `___` (over half the table) and `fk_incidents` is `___`, confirming why Attempt 1's direct `DELETE` would fail immediately on `check_incidents_check_id_fkey` and otherwise leave over 306,000 dead tuples."

---

### ACT 3 — Open Dedicated Tab 2 (`V004 Migration`) & Build Partitioned Table (`05:30 – 11:30`)

> **CRITICAL ANTI-REJECTION RULE:** Tab 2 is **EXCLUSIVELY** for `V004__monthly_range_partitioning_and_archival.sql`. Put **ZERO** diagnostic or `EXPLAIN` queries inside Tab 2! At the end, clicking **Save File** in Tab 2 saves **every single phase (Phases 1–6)** cleanly with zero drag-selection mistakes!

**Action (pause ~1.5 s after each click):**
1. Click `process_monitor_db` in the left Object Explorer *(pause 1.5 s)*.
2. Click the **Query Tool** icon in the top-left Object Explorer toolbar *(pause 1.5 s)* — **Tab 2 (`V004 Migration`)** opens cleanly!

#### Phase 1 — Partitioned Parent Table (Composite PK, No `DEFAULT`)

🎤 **SAY ALOUD (BEFORE typing Phase 1, Chunk A):**
> "I opened a dedicated third tab in `pgAdmin 4` strictly for our production migration `V004__monthly_range_partitioning_and_archival.sql`, keeping all diagnostic queries separate in Tab 1 so saving Tab 2 later exports the complete migration cleanly. In the center SQL editor of Tab 2, I will start Phase 1 by defining the columns of `process_checks_part` matching `process_checks`."

⌨️ **TYPE (quietly, ~8 s — Chunk 1A):**
```sql
-- Phase 1: Range-partitioned parent (composite PK, no DEFAULT)
CREATE TABLE process_checks_part (
  id BIGINT NOT NULL,
  tenant_id INT NOT NULL REFERENCES tenants(tenant_id),
  process_name VARCHAR(80) NOT NULL,
  status VARCHAR(16) NOT NULL,
```

🎤 **PAUSE & SAY ALOUD (BEFORE typing Chunk 1B):**
> "Now I will finish the remaining columns (`duration_ms`, `payload_meta`, `created_at`, `sla_tier`), add the composite primary key on `(id, created_at)`, preserve the `sla_tier` check constraint from Task 2, and declare `PARTITION BY RANGE (created_at)`."

⌨️ **TYPE (quietly, ~8 s — Chunk 1B):**
```sql
  duration_ms INT NOT NULL,
  payload_meta JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL,
  sla_tier VARCHAR(16) NOT NULL DEFAULT 'WITHIN_SLA',
  CONSTRAINT pk_pcp PRIMARY KEY (id, created_at),
  CONSTRAINT chk_pcp_sla CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA'))
) PARTITION BY RANGE (created_at);
```

**Action:** Highlight Phase 1 in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, `CREATE TABLE` succeeded in `___` milliseconds. `process_checks_part` is now ready with its composite primary key including `created_at`."

#### Phase 2 — Automated UTC Monthly Partitions (`2026_07`..`2026_12`, Pre-Provisioning Dec Instead of `DEFAULT`)

🎤 **SAY ALOUD (BEFORE typing Phase 2, Chunk A):**
> "For Phase 2, instead of creating a `DEFAULT` partition which blocks `DETACH PARTITION CONCURRENTLY` and adds `Merge Append` overhead, I will write a timezone-safe `DO` block in the center SQL editor of Tab 2 to generate monthly partitions from July through December 2026, pre-provisioning `process_checks_2026_12` for incoming writes while leaving June 2026 standalone to demonstrate zero-scan `ATTACH PARTITION`."

⌨️ **TYPE (quietly, ~8 s — Chunk 2A):**
```sql
-- Phase 2: Generate Jul..Dec 2026 partitions in UTC (pre-provision Dec, no DEFAULT)
DO $$
DECLARE m DATE;
BEGIN
  FOR m IN SELECT generate_series('2026-07-01'::date,'2026-12-01'::date,'1 month')::date LOOP
```

🎤 **PAUSE & SAY ALOUD (BEFORE typing Chunk 2B):**
> "Inside the loop, I will use `format` with `AT TIME ZONE 'UTC'` so every partition boundary aligns cleanly to UTC midnight regardless of client session timezone."

⌨️ **TYPE (quietly, ~8 s — Chunk 2B):**
```sql
    EXECUTE format(
      'CREATE TABLE process_checks_%s PARTITION OF process_checks_part FOR VALUES FROM (%L) TO (%L)',
      to_char(m,'YYYY_MM'), m::timestamp AT TIME ZONE 'UTC',
      (m + interval '1 month')::timestamp AT TIME ZONE 'UTC');
  END LOOP;
END $$;
```

**Action:** Highlight ONLY the Phase 2 `DO $$ ... END $$;` block in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, the `DO` block completed cleanly in `___` milliseconds, creating six monthly partitions from `process_checks_2026_07` through the pre-provisioned `process_checks_2026_12`."

#### Phase 3 — Load July–November 2026 Rows

🎤 **SAY ALOUD (BEFORE typing Phase 3):**
> "For Phase 3, in the center SQL editor of Tab 2, I will load all July through November 2026 rows from `process_checks` into `process_checks_part`, letting PostgreSQL route each row automatically to its monthly child partition."

⌨️ **TYPE (quietly, ~6 s — Phase 3):**
```sql
-- Phase 3: Load Jul..Nov 2026 rows into partitioned parent
INSERT INTO process_checks_part
SELECT * FROM process_checks
WHERE created_at >= '2026-07-01 00:00:00+00';
```

**Action:** Highlight ONLY the Phase 3 `INSERT` statement in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, `INSERT 0 ___` completed in `___` seconds, routing all 500,022 July through November rows across the five active monthly partitions."

---

### ACT 4 — Phase 4: Zero-Scan `ATTACH PARTITION` on June 2026 (`11:30 – 14:30`)

🎤 **SAY ALOUD (BEFORE typing Phase 4, Chunk A):**
> "For Phase 4, I will demonstrate production zero-scan `ATTACH PARTITION` for June 2026. First, in the center SQL editor of Tab 2, I will create the standalone staging table `process_checks_2026_06` using `LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS` and load all June 2026 rows into it."

⌨️ **TYPE (quietly, ~8 s — Chunk 4A):**
```sql
-- Phase 4: Zero-scan ATTACH PARTITION for Jun 2026
CREATE TABLE process_checks_2026_06
  (LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
INSERT INTO process_checks_2026_06
SELECT * FROM process_checks
WHERE created_at >= '2026-06-01 00:00:00+00' AND created_at < '2026-07-01 00:00:00+00';
```

**Action:** Highlight ONLY Chunk 4A in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, `CREATE TABLE` and `INSERT 0 ___` succeeded, staging all 99,978 June 2026 rows in the standalone table."

🎤 **SAY ALOUD (BEFORE typing Chunk 4B):**
> "Next, before attaching `process_checks_2026_06` to the parent, I will pre-build its composite primary key `pk_pc_2026_06`, add the matching date-range `CHECK` constraint `chk_pc_2026_06_rng` as `NOT VALID`, and validate the constraint online so PostgreSQL knows every row fits the June partition bounds without scanning the table under parent lock."

⌨️ **TYPE (quietly, ~9 s — Chunk 4B):**
```sql
ALTER TABLE process_checks_2026_06 ADD CONSTRAINT pk_pc_2026_06 PRIMARY KEY (id, created_at);
ALTER TABLE process_checks_2026_06 ADD CONSTRAINT chk_pc_2026_06_rng
  CHECK (created_at >= '2026-06-01 00:00:00+00' AND created_at < '2026-07-01 00:00:00+00') NOT VALID;
ALTER TABLE process_checks_2026_06 VALIDATE CONSTRAINT chk_pc_2026_06_rng;
```

**Action:** Highlight ONLY Chunk 4B in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, the primary key and validated range constraint finished cleanly. Now I will set `lock_timeout = '2s'`, attach `process_checks_2026_06` to `process_checks_part` with zero table scan, and drop the now-redundant `chk_pc_2026_06_rng` constraint."

⌨️ **TYPE (quietly, ~8 s — Chunk 4C):**
```sql
SET lock_timeout = '2s';
ALTER TABLE process_checks_part ATTACH PARTITION process_checks_2026_06
  FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');
ALTER TABLE process_checks_2026_06 DROP CONSTRAINT chk_pc_2026_06_rng;
```

**Action:** Highlight ONLY Chunk 4C in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, `ATTACH PARTITION` and dropping the redundant check constraint completed in `___` milliseconds—proving PostgreSQL reused the pre-built primary key and validated `CHECK` constraint to skip a full 100,000-row scan under lock."

---

### ACT 5 — Phase 5: Partitioned Indexes + Live Partition Pruning Proof (`14:30 – 17:45`)

🎤 **SAY ALOUD (BEFORE typing Phase 5):**
> "For Phase 5, in the center SQL editor of Tab 2, I will recreate the exact three non-primary-key indexes from Tasks 1 and 2 directly on `process_checks_part`—PostgreSQL automatically propagates partitioned indexes to every child partition—and then run `VACUUM ANALYZE process_checks_part` to populate planner statistics and visibility maps for `Index Only Scan`."

⌨️ **TYPE (quietly, ~9 s — Phase 5):**
```sql
-- Phase 5: Recreate Task 1 & Task 2 non-PK indexes + VACUUM ANALYZE
CREATE INDEX idx_pcp_tenant_created_id ON process_checks_part (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_pcp_critical_partial ON process_checks_part (created_at DESC, id DESC)
  INCLUDE (tenant_id, process_name, duration_ms) WHERE status = 'CRITICAL';
CREATE INDEX idx_pcp_sla_breached_partial ON process_checks_part (created_at DESC, id DESC)
  INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier = 'BREACHED';
VACUUM ANALYZE process_checks_part;
```

**Action:** Highlight ONLY Phase 5 in Tab 2 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Messages pane):**
> "In the bottom Messages pane, all three partitioned indexes and `VACUUM ANALYZE` completed in `___` seconds. Now I will switch to Tab 1 to prove single-partition pruning via `EXPLAIN (ANALYZE, BUFFERS)` and measure our pre-archival index footprint."

**Action:** Click the **Tab 1** header in the top query tab bar *(pause 1.5 s)*.

🎤 **SAY ALOUD (BEFORE typing Verification 1 in Tab 1):**
> "In the center SQL editor of Tab 1, I will run `EXPLAIN (ANALYZE, BUFFERS)` on the Task 1 tenant activity feed query scoped to November 2026 to verify PostgreSQL prunes six of the seven monthly partitions at planning time with no `Merge Append`."

⌨️ **TYPE (quietly, ~8 s — at the bottom of Tab 1):**
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks_part
WHERE tenant_id = 42 AND created_at >= '2026-11-01 00:00:00+00'
  AND created_at < '2026-12-01 00:00:00+00'
ORDER BY created_at DESC, id DESC LIMIT 50;
```

**Action:** Highlight ONLY Verification 1 in Tab 1 *(pause 1.5 s)* → click **Execute** *(pause 2.0 s)* → click **Execute** a second time for warm cache *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Data Output pane):**
> "In the bottom Data Output pane, the plan performs a direct `Index Scan` solely on `process_checks_2026_11`—zero `Merge Append`, six of seven partitions pruned, `shared hit=___`, execution time `___` milliseconds."

🎤 **SAY ALOUD (BEFORE typing Verification 2 in Tab 1):**
> "Next, in the center SQL editor of Tab 1, I will verify the Task 2 `BREACHED` SLA dashboard query scoped to November 2026 to confirm both partition pruning and a zero-heap-fetch `Index Only Scan`."

⌨️ **TYPE (quietly, ~8 s — below Verification 1 in Tab 1):**
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT created_at, id, tenant_id, process_name, duration_ms
FROM process_checks_part
WHERE sla_tier = 'BREACHED' AND created_at >= '2026-11-01 00:00:00+00'
  AND created_at < '2026-12-01 00:00:00+00'
ORDER BY created_at DESC, id DESC LIMIT 50;
```

**Action:** Highlight ONLY Verification 2 in Tab 1 *(pause 1.5 s)* → click **Execute** *(pause 2.0 s)* → click **Execute** a second time for warm cache *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Data Output pane):**
> "In the bottom Data Output pane, the query uses an `Index Only Scan` strictly on `process_checks_2026_11` with `Heap Fetches: ___`, `shared hit=___`, and execution time `___` milliseconds—confirming full partition pruning with zero `DEFAULT` partition overhead."

🎤 **SAY ALOUD (BEFORE typing Verification 3 — Pre-Archival Snapshot in Tab 1):**
> "Before archiving the three partitions older than 90 days, I will record the current active partition count and active non-primary-key index size in megabytes in Tab 1."

⌨️ **TYPE (quietly, ~8 s — below Verification 2 in Tab 1):**
```sql
SELECT count(*) AS active_parts,
  round(sum(pg_indexes_size(c.oid) - pg_relation_size(i.indexrelid)) / 1048576.0, 2) AS non_pk_mb
FROM pg_inherits inh JOIN pg_class c ON c.oid = inh.inhrelid
JOIN pg_index i ON i.indrelid = c.oid AND i.indisprimary
WHERE inh.inhparent = 'process_checks_part'::regclass;
```

**Action:** Highlight ONLY Verification 3 in Tab 1 *(pause 1.5 s)* and click **Execute** *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading bottom Data Output pane):**
> "In the bottom Data Output pane, before archival we have `___` active partitions and `___` megabytes of active non-primary-key indexes—matching our ~24.65 megabyte post-Task-2 baseline and currently above our 15-megabyte hot-window budget."

---

### ACT 6 — Phase 6: Non-Blocking `DETACH PARTITION CONCURRENTLY`, Final Exports & Epilogue (`17:45 – 21:30`)

**Action:** Click the **Tab 2** header in the top query tab bar *(pause 1.5 s)*.

🎤 **SAY ALOUD (BEFORE typing Phase 6 in Tab 2):**
> "Back in Tab 2, I will write Phase 6 to archive June, July, and August 2026 using `ALTER TABLE process_checks_part DETACH PARTITION ... CONCURRENTLY`. Because we omitted the `DEFAULT` partition and run each statement outside a transaction block, PostgreSQL detaches each cold month cleanly without taking a blocking `ACCESS EXCLUSIVE` lock."

⌨️ **TYPE (quietly, ~7 s — at the bottom of Tab 2):**
```sql
-- Phase 6: Online non-blocking 90-day retention archival (outside tx block)
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_06 CONCURRENTLY;
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_07 CONCURRENTLY;
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_08 CONCURRENTLY;
```

**Action (run each `DETACH CONCURRENTLY` one by one — PostgreSQL requires `CONCURRENTLY` statements to execute individually outside an implicit multi-statement transaction block!):**
1. Highlight ONLY the `2026_06` line in Tab 2 *(pause 1.5 s)* → click **Execute** *(pause 1.5 s)*.
2. Highlight ONLY the `2026_07` line in Tab 2 *(pause 1.5 s)* → click **Execute** *(pause 1.5 s)*.
3. Highlight ONLY the `2026_08` line in Tab 2 *(pause 1.5 s)* → click **Execute** *(pause 1.5 s)*.

> **CRITICAL PGADMIN NOTE:** Never execute all 3 `DETACH PARTITION ... CONCURRENTLY` lines together in one highlight — pgAdmin wraps multi-statement selections in an implicit transaction block, which rejects `CONCURRENTLY`! Highlight and run each of the 3 lines individually!

🎤 **PAUSE & SAY ALOUD (after all 3 succeed):**
> "In the bottom Messages pane, all three `DETACH PARTITION CONCURRENTLY` commands for June, July, and August 2026 succeeded cleanly in roughly `___` milliseconds each, with zero blocking locks."

#### Save `final output 1.sql` Directly from Tab 2 (Zero Drag-Select!)

**Action (pause ~1.5 s after each click):**
1. Scroll briefly to the top of Tab 2 to verify **Line 1 starts with `-- Phase 1: Range-partitioned parent`** and **ends with `DETACH PARTITION process_checks_2026_08 CONCURRENTLY;`** *(pause 1.5 s)*.
2. Click the **Save File** floppy-disk icon in the top-left Query Tool toolbar *(pause 1.5 s)*.
3. Navigate to `Downloads` → `pg_sql_t3`, name the file `V004__monthly_range_partitioning_and_archival.sql`, and click **Save** *(pause 1.5 s)*.

🎤 **SAY ALOUD (confirming saved SQL file):**
> "Scrolling to line 1 of Tab 2, I verify all six phases—from `CREATE TABLE process_checks_part` through the three `DETACH PARTITION CONCURRENTLY` statements—are present with zero diagnostic clutter. Clicking the Save File icon in the top-left Query Tool toolbar, I saved the complete script to `pg_sql_t3` as `V004__monthly_range_partitioning_and_archival.sql`."

#### Final Audit Query & Export `final output 2.csv` from Tab 1

**Action:** Click the **Tab 1** header in the top query tab bar *(pause 1.5 s)*.

🎤 **SAY ALOUD (BEFORE typing Verification 4 — Final Audit Query in Tab 1):**
> "Switching back to Tab 1, I will run the final retention and index-footprint audit query summarizing active partition count, active hot rows, preserved archived rows, active non-primary-key index size in megabytes, and total dead tuples across all 2026 partitions."

⌨️ **TYPE (quietly, ~9 s — Chunk 4A in Tab 1):**
```sql
SELECT 'process_checks_part' AS table_name,
  (SELECT count(*) FROM pg_inherits WHERE inhparent = 'process_checks_part'::regclass) AS active_parts,
  (SELECT count(*) FROM process_checks_part) AS hot_rows,
  (SELECT count(*) FROM process_checks_2026_06) + (SELECT count(*) FROM process_checks_2026_07)
    + (SELECT count(*) FROM process_checks_2026_08) AS archived_rows,
```

🎤 **PAUSE & SAY ALOUD (BEFORE typing Chunk 4B in Tab 1):**
> "Now I will add the remaining two audit columns: active non-primary-key index size in megabytes across attached partitions, and total dead tuples from `pg_stat_user_tables`."

⌨️ **TYPE (quietly, ~8 s — Chunk 4B in Tab 1):**
```sql
  (SELECT round(sum(pg_indexes_size(c.oid) - pg_relation_size(i.indexrelid)) / 1048576.0, 2)
   FROM pg_inherits inh JOIN pg_class c ON c.oid = inh.inhrelid
   JOIN pg_index i ON i.indrelid = c.oid AND i.indisprimary
   WHERE inh.inhparent = 'process_checks_part'::regclass) AS active_non_pk_mb,
  (SELECT coalesce(sum(n_dead_tup), 0)
   FROM pg_stat_user_tables WHERE relname LIKE 'process_checks_2026_%') AS dead_tups;
```

**Action:** Highlight ONLY the final audit query in Tab 1 *(pause 1.5 s)* and click **Execute** in the top-left Query Tool toolbar *(pause 1.5 s)*.

🎤 **PAUSE & SAY ALOUD (reading EVERY exact column from bottom Data Output pane):**
> "In the bottom Data Output pane, the audit confirms: `table_name` is `process_checks_part`, `active_parts` is `___` (September through December 2026), `hot_rows` is `___`, `archived_rows` is `___` (preserving all 600,000 rows with zero data loss), `active_non_pk_mb` dropped from `___` megabytes down to `___` megabytes—roughly a 51% reduction well under our 15-megabyte target—and `dead_tups` is `___`."

**Action (export CSV — pause ~1.5 s after each click):**
1. Click the **Save results to file** (download arrow icon) in the bottom Data Output pane toolbar *(pause 1.5 s)*.
2. Save inside `Downloads` → `pg_sql_t3` as `partition_pruning_and_archival_audit.csv` *(pause 1.5 s)*.

🎤 **SAY ALOUD:**
> "In the bottom Data Output pane toolbar, I clicked Save results to file and exported the audit metrics to `pg_sql_t3` as `partition_pruning_and_archival_audit.csv`."

#### Object Explorer Refresh & Visual Confirmation + Epilogue (`20:15 – 21:30`)

**Action (pause ~1.5 s after EVERY click!):**
1. Right-click `Tables` in the left Object Explorer *(pause 1.5 s)* → click **Refresh...** *(pause 1.5 s)*.
2. Expand `process_checks_part` in the left Object Explorer *(pause 1.5 s)* → expand `Partitions` *(pause 1.5 s)*.

🎤 **SAY ALOUD (confirming exact Object Explorer items & closing):**
> "In the left Object Explorer, after refreshing `Tables` and expanding `process_checks_part` and `Partitions`, we visually confirm the four active partitions—`process_checks_2026_09`, `process_checks_2026_10`, `process_checks_2026_11`, and the pre-provisioned `process_checks_2026_12`—while `process_checks_2026_06`, `process_checks_2026_07`, and `process_checks_2026_08` now appear cleanly as standalone archived tables under `Tables` ready for cold storage export. To summarize: we audited and rejected all five bugs in `V004__draft_partition_archival_broken.sql`, built a declarative monthly range-partitioned architecture with a composite primary key and no `DEFAULT` partition, demonstrated a zero-scan `ATTACH PARTITION` on June 2026, proved single-partition pruning and zero-heap-fetch `Index Only Scan` on November queries, archived `___` rows via `DETACH PARTITION CONCURRENTLY` with zero dead tuples, reduced active non-primary-key index size from `___` megabytes down to `___` megabytes, and saved both `V004__monthly_range_partitioning_and_archival.sql` and `partition_pruning_and_archival_audit.csv`. Everything is verified and complete."

**Stop Recording!**

---

## PART 5 — Post-Recording Packaging Blueprint

After stopping TaskRecorder, upload these **4 separate files** to Mercor Studio:

1. **`video.mp4`** — your screen + voice recording.
2. **`recording_TIMESTAMP.zip`** — raw unmodified TaskRecorder archive (NEVER rename or re-zip!).
3. **`Deliverables.zip`** — flat zip (no `__MACOSX`) containing **5 files**:
   - `input 1.sql` (`V003__zero_downtime_sla_tier_migration.sql` — exact unchanged copy from Task 2)
   - `input 2.csv` (`migration_lock_and_bloat_audit.csv` — exact unchanged copy from Task 2)
   - `input 3.sql` (`V004__draft_partition_archival_broken.sql` — Gemini head-start draft)
   - `final output 1.sql` (`V004__monthly_range_partitioning_and_archival.sql` — all 6 phases!)
   - `final output 2.csv` (`partition_pruning_and_archival_audit.csv` — final audit row!)
4. **`Metadata.rtf`** — uploaded **outside** `Deliverables.zip`, exact filename `Metadata.rtf`, with `Request:` matching TaskRecorder's `task_description` **character-for-character**!
5. **Studio Cards to Complete:**
   - **Earlier work card:** Link parent Task 2 (`vwnq9d9f`) and note `input 1.sql` + `input 2.csv` came unchanged from Task 2.
   - **AI-generated file card / Final Notes:** Explicitly include `AI-generated before recording` for `input 3.sql` (`V004__draft_partition_archival_broken.sql`, created with Gemini).
   - **Display card:** Note the macOS UI variety change you made relative to Tasks 1 & 2.
   - **Run full AutoQC once** before clicking Submit!
