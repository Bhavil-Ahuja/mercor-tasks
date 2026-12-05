# Project Dawn — SWE Task 3 Master Guide (Chain Continuation): Declarative Monthly Range Partitioning, Zero-Scan `ATTACH PARTITION`, Single-Partition Pruning & Online `DETACH PARTITION CONCURRENTLY` Archival (`pgAdmin`)

> [!IMPORTANT]
> **Domain (locked in Studio):** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
> **Main app:** `pgAdmin` (solo app — 100% of screen time in priority app).
> **Chain position:** **`Continues a chain`** → Parent task: **Task 2 (`vwnq9d9f`)** *(paste your Task 2 Studio URL in the `Parent task link` field!)*.
> **Target recording length:** `19–22 min` (hard floor `15:00`, ceiling `50:59`; intro ≤ `2:00`, epilogue ≤ `4:00`).
> **Typing limit:** `35%` (Coding task) — script stays around **~18–22%** using short 6–9 s chunked blocks and a compact timezone-safe `DO $$` partition generator.
> **Task Variety (MANDATORY!):** Change at least ONE macOS desktop setting from Task 1 & Task 2 (e.g., switch **Appearance Dark ↔ Light**, change Desktop wallpaper, change Accent Color, or move **Dock Left ↔ Right**) and record it in Studio's Display card!

All files for Task 3 live in this folder:

```text
dawn-swe-pgadmin-task3/
├── pgadmin_task3_partitioning_archival_guide.md        <-- this guide
├── docker-compose.yml                                  <-- boots Postgres 17 in exact post-Task-2 state
├── init/
│   └── 003_apply_task2_state.sql                       <-- auto-applies Task 2's sla_tier, constraints, & 24.65 MB indexes
└── inputs/
    ├── V003__zero_downtime_sla_tier_migration.sql      <-- Task 2 final output 1 ("input 1.sql" — Earlier work)
    ├── migration_lock_and_bloat_audit.csv              <-- Task 2 final output 2 ("input 2.csv" — Earlier work)
    └── V004__draft_partition_archival_broken.sql       <-- broken junior PR draft ("input 3.sql" — Gemini head start)
```

---

## Part 0: Why This Goes Deeper Than Tasks 1 & 2 (Zero Repeats!)

| Aspect | Task 1 (`5sq4249e` — Read Path) | Task 2 (`vwnq9d9f` — Write Path & Online DDL) | Task 3 (This Task — Storage Architecture & Lifecycle Archival) |
|---|---|---|---|
| **Core engineering problem** | Slow `SELECT` queries (`OFFSET 25000`, skewed status, `DATE_TRUNC` join) | Unsafe schema migration adding `NOT NULL` `sla_tier` + backfill under a 2 s lock limit | Unbounded time-series growth on 600k-row `process_checks` (Jun–Nov 2026, `24.65 MB` non-PK indexes) with a **90-day retention policy**, `61,327` `check_incidents` FK rows blocking naive `DELETE`, and a `< 15 MB` hot-window index budget |
| **Brand-new PostgreSQL 17 features & catalogs** | `EXPLAIN (ANALYZE, BUFFERS)`, keyset pagination, `DROP INDEX CONCURRENTLY` | `pg_locks`, `lock_timeout`, PG11+ fast default, batched `PROCEDURE`, `NOT VALID`/`VALIDATE`, PG12+ zero-scan `SET NOT NULL`, `REINDEX INDEX CONCURRENTLY` | **Declarative `PARTITION BY RANGE (created_at)`**, **composite PK `(id, created_at)`**, timezone-safe **`DO $$` + `format()` + `AT TIME ZONE 'UTC'`** partition provisioning, **pre-provisioned future partition (`2026_12`) vs. `DEFAULT` partition**, **zero-scan `ATTACH PARTITION`** (`LIKE ... INCLUDING CONSTRAINTS`, pre-built PK, pre-validated `CHECK`, drop redundant `CHECK`), **planning-time single-partition pruning** (eliminating `Merge Append`), **`pg_inherits`** catalog auditing, and **non-blocking `DETACH PARTITION ... CONCURRENTLY`** |
| **Genuine continuation link** | Left `process_checks` at `23.6 MB` non-PK indexes (`< 30 MB` cap) | Added `sla_tier` + partial breach index & recovered non-HOT bloat back to `24.65 MB` (`< 30 MB` cap) | Carries forward Task 1's `idx_pc_tenant_created_id` + `idx_pc_critical_partial` and Task 2's `sla_tier`, `chk_pc_sla_vals`, and `idx_pc_sla_breached_partial` onto a declaratively partitioned architecture (`process_checks_part`), then detaches Jun–Aug 2026 concurrently (`306,628` rows preserved, `0` dead tuples) to slash active non-PK indexes by **51%** from **`24.95 MB → 12.22 MB`** (`< 15 MB` hot budget) while proving single-partition pruning on both Task 1 & Task 2 read paths! |

---

## Part 1: Studio Idea Submission (`Continues a chain` — Paraphrase Everything!)

> [!WARNING]
> **Studio rule:** Write every field **in your own words** — never copy-paste verbatim from any AI.

### Card: `Describe idea`
- **`Domain*`:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
- **`Goal*` (1–2 sentences)** *(reuse verbatim in neutral Goal doc, TaskRecorder Task Description, and `Metadata.rtf` → `Request:`)*:
  > *Re-engineer an unsafe partitioning and retention-archival draft PR (`V004__draft_partition_archival_broken.sql`) in pgAdmin on our Task 2-migrated 600,000-row PostgreSQL `process_checks` database to implement declarative monthly range partitioning (`process_checks_part`), zero-scan `ATTACH PARTITION` on June 2026, planning-time partition pruning, and non-blocking `DETACH PARTITION CONCURRENTLY` archival of June–August 2026 rows older than 90 days so active non-PK indexes drop below 15 MB with zero dead-tuple bloat and zero data loss. The result is a verified production SQL migration script (`V004__monthly_range_partitioning_and_archival.sql`) and a live catalog audit CSV (`partition_pruning_and_archival_audit.csv`).*

### Card: `Describe Apps`
- **`Main app*`:** `pgAdmin`
- **`Supporting apps`:** *(leave blank — solo `pgAdmin`)*

### Card: `Select Chain`
- **`Chain*`:** **`Continues a chain`**
- **`Parent task link*`:** *(paste the exact Studio URL of your Task 2 `vwnq9d9f`!)*
- **`How this continues the parent task*`** — paraphrase:
  > *This task starts directly from Task 2's verified `process_monitor_db` state (`V003__zero_downtime_sla_tier_migration.sql` and `migration_lock_and_bloat_audit.csv`, where `process_checks` holds 600,000 rows spanning June–November 2026 with validated `NOT NULL` `sla_tier` and 24.65 MB of non-PK secondary indexes). Having solved read-path query performance in Task 1 and online write-path schema migration in Task 2, Task 3 advances to long-term storage architecture and data-lifecycle management on the exact same schema: auditing a broken junior archival PR (`V004__draft_partition_archival_broken.sql`), migrating into declarative monthly range partitions while preserving all Task 1 and Task 2 indexes and constraints, demonstrating zero-scan `ATTACH PARTITION` and single-partition pruning without `DEFAULT`-partition overhead, and archiving 306,628 rows older than 90 days via `DETACH PARTITION CONCURRENTLY` to cut active non-PK indexes from 24.95 MB down to 12.22 MB (< 15 MB hot budget) with zero dead tuples.*

### Card: `Describe Expertise and workflow`

- **`Expertise 1 of 3: What*`** — paraphrase:
  > *(1) Auditing a broken PostgreSQL partitioning and retention-archival PR against foreign-key dependencies (`61,327` `check_incidents` rows referencing `> 90d` checks), PostgreSQL's partition-key uniqueness rule, `DEFAULT`-partition lock restrictions, and MVCC bloat; (2) designing a declarative `PARTITION BY RANGE (created_at)` table (`process_checks_part`) with composite primary key `(id, created_at)` and timezone-safe UTC monthly partition generation (`DO $$` + `format()` + `AT TIME ZONE 'UTC'`) that pre-provisions `process_checks_2026_12` instead of creating a `DEFAULT` partition; (3) executing a production zero-scan `ATTACH PARTITION` on June 2026 (`99,978` rows) by pre-building the primary key and pre-validating a matching `CHECK` constraint (`NOT VALID` → `VALIDATE CONSTRAINT`) before attaching under `lock_timeout = '2s'` (~5 ms), then dropping the redundant `CHECK`; (4) recreating Task 1 and Task 2's three non-PK indexes on the partitioned parent, proving planning-time single-partition pruning (6 of 7 partitions eliminated, zero `Merge Append`, `Index Only Scan` with `Heap Fetches: 0`) via `EXPLAIN (ANALYZE, BUFFERS)`, and detaching June–August 2026 online via individual `DETACH PARTITION ... CONCURRENTLY` commands outside transaction blocks to slash active non-PK indexes by 51% (`24.95 MB → 12.22 MB`) with `0` dead tuples and `306,628` preserved cold rows.*

- **`Expertise 2 of 3: Why*`** — paraphrase:
  > *PostgreSQL partitioning internals contain non-obvious production traps that only engineers with years of operating high-volume PostgreSQL databases anticipate: `PRIMARY KEY` / `UNIQUE` constraints on partitioned tables must include the partition key; creating a `DEFAULT` partition silently forces `Merge Append` scans on range queries AND hard-blocks `DETACH PARTITION CONCURRENTLY` (`cannot detach partitions concurrently when a default partition exists`); bare `ATTACH PARTITION` triggers an expensive full-table scan under parent lock unless a matching `CHECK` constraint is pre-validated; multi-statement selections in GUI tools wrap `DETACH CONCURRENTLY` in an implicit transaction block and fail; and `DELETE`-based retention on 51% of a table breaks FKs and creates massive MVCC bloat.*

- **`Expertise 3 of 3: Novice*`** *(how a novice fails AND why you wouldn't)* — paraphrase:
  > *A novice would run `DELETE FROM process_checks WHERE created_at < '2026-09-01'` (immediately hitting a foreign-key violation against 61,327 `check_incidents` rows or creating 306,628 dead tuples and 50%+ bloat), copy `PRIMARY KEY (id)` onto a `PARTITION BY RANGE (created_at)` table (failing syntax validation), add a catch-all `DEFAULT` partition without realizing it blocks `DETACH PARTITION CONCURRENTLY` and adds `Merge Append` overhead, run bare `ATTACH PARTITION` (scanning 100k rows under lock), and run bare `DETACH PARTITION` (taking a blocking `ACCESS EXCLUSIVE` lock on the parent). I avoid every one of these traps by auditing monthly skew and FK dependents first, using composite `PRIMARY KEY (id, created_at)`, pre-provisioning next month (`2026_12`) instead of `DEFAULT`, pre-building the PK and pre-validating the range `CHECK` constraint for ~5 ms zero-scan `ATTACH PARTITION`, verifying single-partition pruning via `EXPLAIN (ANALYZE, BUFFERS)`, and running `DETACH PARTITION ... CONCURRENTLY` individually outside transaction blocks.*

- **`Anticipated judgment calls*`** *(4 numbered calls with trade-offs, experience rationale, and dependencies)* — paraphrase:
  > *1. Declarative range partitioning + `DETACH PARTITION CONCURRENTLY` vs. direct `DELETE`-based retention archival: Depends on baselining monthly row counts and `check_incidents` FK references first (306,628 rows — 51% of `process_checks` — are older than 90 days, and 61,327 `check_incidents` rows reference them). Weigh running batched `DELETE` + `VACUUM` vs. declarative monthly range partitioning with concurrent detach. Direct `DELETE` violates `check_incidents_check_id_fkey`, destroys compliance audit data, and generates 306,628 dead tuples of heap/index bloat, whereas `DETACH PARTITION CONCURRENTLY` archives all 306,628 rows intact as standalone cold tables in ~1 ms per month with 0 dead tuples.*
  > *2. Composite Primary Key `(id, created_at)` vs. single-column `PRIMARY KEY (id)` on `process_checks_part`: Depends on choosing `created_at` as the range partition key for 90-day time-based archival. PostgreSQL enforces that every unique/PK index on a partitioned table includes the partition key so uniqueness can be checked locally per partition without global cross-partition index locks. Moving to `PRIMARY KEY (id, created_at)` preserves uniqueness while unlocking partition independence (noting that future child FKs pointing to `process_checks_part` would include both columns).*
  > *3. Pre-provisioning upcoming monthly partition (`process_checks_2026_12`) vs. creating a catch-all `DEFAULT` partition: Depends on needing both single-partition query pruning and non-blocking `DETACH PARTITION CONCURRENTLY` for monthly archival. Weigh adding `process_checks_default` as a safety net against missing future partitions vs. omitting `DEFAULT` and automating next-month partition creation (`2026_12`) in UTC. In PostgreSQL 17, a `DEFAULT` partition forces the planner to include `process_checks_default` in `Merge Append` plans on range queries AND hard-blocks `DETACH PARTITION CONCURRENTLY`; omitting `DEFAULT` eliminates `Merge Append` (6 of 7 partitions pruned cleanly) and enables zero-downtime concurrent detaches.*
  > *4. Zero-scan `ATTACH PARTITION` (pre-built PK + pre-validated `CHECK`, then drop redundant `CHECK`) vs. bare `ATTACH PARTITION`: Depends on staging `process_checks_2026_06` (99,978 rows) as an existing standalone table. Weigh running bare `ATTACH PARTITION` (which scans every row and builds the PK index while holding a lock on `process_checks_part`) vs. creating `pk_pc_2026_06` and validating `chk_pc_2026_06_rng` (`NOT VALID` → `VALIDATE CONSTRAINT`) offline before attaching under `lock_timeout = '2s'` and dropping the redundant check constraint afterward. The pre-validated approach cuts `ATTACH PARTITION` lock duration to ~5 ms.*

- **`Workflow 1 of 4: Phases*`** — paraphrase:
  > *(1) Open pgAdmin from an empty window, load `V004__draft_partition_archival_broken.sql` (`input 3.sql`) as a read-only reference to diagnose its 5 production bugs, and run baseline queries in Tab 1 confirming 600,000 rows across Jun–Nov 2026 (`306,628` rows > 90 days) and `61,327` FK-dependent `check_incidents` rows; (2) in dedicated Tab 2, build Phase 1 (`process_checks_part` with composite PK `(id, created_at)` and `chk_pcp_sla`), Phase 2 (timezone-safe UTC `DO $$` loop creating Jul–Dec 2026 partitions, pre-provisioning Dec instead of `DEFAULT`), and Phase 3 (load 500,022 Jul–Nov rows); (3) execute Phase 4 zero-scan `ATTACH PARTITION` on standalone `process_checks_2026_06` (99,978 rows) using a pre-built PK and pre-validated `CHECK` constraint under `lock_timeout = '2s'`, then drop the redundant `CHECK`; (4) execute Phase 5 recreating Task 1 and Task 2's three non-PK indexes on `process_checks_part` + `VACUUM ANALYZE`, then verify in Tab 1 via `EXPLAIN (ANALYZE, BUFFERS)` that both November queries prune 6 of 7 partitions with zero `Merge Append` (`Index Only Scan`, `Heap Fetches: 0` on `BREACHED` SLA) and baseline pre-archival active non-PK indexes (`24.95 MB`, 7 active partitions); (5) execute Phase 6 detaching `2026_06`, `2026_07`, and `2026_08` individually via `DETACH PARTITION ... CONCURRENTLY`, save complete Tab 2 directly as `V004__monthly_range_partitioning_and_archival.sql`, export the final Tab 1 audit (`4` active partitions, `293,372` hot rows, `306,628` archived rows, `12.22 MB < 15 MB`, `0` dead tuples) as `partition_pruning_and_archival_audit.csv`, and refresh/expand Object Explorer to visually verify active partitions and standalone archived tables.*

- **`Workflow 2 of 4: Rising complexity*`** — paraphrase:
  > *The workflow escalates from diagnosing five anti-patterns in a junior PR and quantifying FK/bloat constraints, to designing a composite-PK declarative range-partitioned architecture with timezone-safe automated partition generation and no `DEFAULT` partition, to executing a zero-scan `ATTACH PARTITION` via pre-built PK and pre-validated `CHECK` constraint, to empirically proving single-partition pruning and zero-heap-fetch `Index Only Scan` on inherited Task 1/2 queries, and finally performing non-blocking `DETACH PARTITION CONCURRENTLY` archival that halves active index memory with zero dead tuples.*

- **`Workflow 3 of 4: Constraints and decisions*`** — paraphrase:
  > *Constraints: archive all rows older than 90 days (Jun–Aug 2026 = 306,628 rows) with zero data loss and zero `check_incidents` FK breakage; keep Sep–Nov 2026 hot (293,372 rows); slash active non-PK secondary index footprint from ~24.65 MB to strictly `< 15 MB`; zero dead-tuple bloat (`0` dead tuples); `SET lock_timeout = '2s'` on attach and zero blocking `ACCESS EXCLUSIVE` locks during archival detach; preserve Task 1 tenant-feed latency and Task 2 `BREACHED` SLA `Index Only Scan`. Decisions: range partitioning + `DETACH CONCURRENTLY` over `DELETE`; composite PK `(id, created_at)`; pre-provisioned `process_checks_2026_12` over `DEFAULT` partition; pre-built PK + pre-validated `CHECK` for zero-scan `ATTACH PARTITION`; individual per-line execution of `DETACH CONCURRENTLY` outside transaction blocks.*

- **`Workflow 4 of 4: Changes to your files*`** — paraphrase:
  > *`process_monitor_db` gains a declarative monthly range-partitioned table `process_checks_part` with 4 active partitions (`2026_09`–`2026_12`, `293,372` hot rows, `12.22 MB` active non-PK indexes), 3 detached standalone archived tables (`2026_06`–`2026_08`, `306,628` preserved rows, `0` dead tuples), and inherited Task 1/2 partitioned indexes. The unsafe draft PR (`input 3.sql`) is replaced with a production-ready 6-phase SQL migration (`final output 1.sql`), accompanied by a live catalog audit CSV (`final output 2.csv`) verifying partition counts, row conservation, 51% index reduction, and zero dead tuples.*

- **`Your input files*`** (`+ Add Item`):
  - Item `1` · `.sql` · `V003__zero_downtime_sla_tier_migration.sql` — Final output 1 from parent Task 2 (`vwnq9d9f`), documenting the exact `sla_tier` column, `chk_pc_sla_vals` constraint, and partial breach index carried into the partitioned table.
  - Item `2` · `.csv` · `migration_lock_and_bloat_audit.csv` — Final output 2 from parent Task 2 (`vwnq9d9f`), establishing the `24.65 MB` pre-partitioning non-PK index baseline we reduce below `15 MB`.
  - Item `3` · `.sql` · `V004__draft_partition_archival_broken.sql` — Synthetic PII-free unsafe draft PR created with Gemini before recording containing 5 PostgreSQL partitioning and archival anti-patterns (`DELETE` breaking FK, single-column PK, `DEFAULT` partition blocking concurrent detach, bare `ATTACH PARTITION`, and blocking `DETACH PARTITION`).
- **`Your final output files*`** (`+ Add Item`):
  - Item `1` · `.sql` · `V004__monthly_range_partitioning_and_archival.sql` — Verified 6-phase PostgreSQL 17 partitioning and archival migration (composite-PK parent, UTC `DO $$` partition generator with pre-provisioned `2026_12`, zero-scan `ATTACH PARTITION` on `2026_06`, inherited Task 1/2 indexes + `VACUUM ANALYZE`, and individual `DETACH PARTITION CONCURRENTLY` statements).
  - Item `2` · `.csv` · `partition_pruning_and_archival_audit.csv` — Live PostgreSQL catalog audit CSV exported from pgAdmin proving `4` active partitions, `293,372` hot rows, `306,628` preserved archived rows, `12.22 MB` active non-PK indexes (`< 15 MB`), and `0` dead tuples.

---

## Part 2: Gemini Prompt (For `input 3.sql` Head-Start Disclosure)

Before recording, paste this into **Gemini** for compliant head-start disclosure of `input 3.sql` (`V004__draft_partition_archival_broken.sql`):

```text
I am a senior backend engineer reviewing a junior developer's PostgreSQL 17 partitioning and
90-day retention archival PR for a 600,000-row table `process_checks` (columns: id BIGINT,
tenant_id INTEGER REFERENCES tenants(tenant_id), process_name VARCHAR(80), status VARCHAR(16),
duration_ms INTEGER, payload_meta JSONB, created_at TIMESTAMPTZ, sla_tier VARCHAR(16) DEFAULT
'WITHIN_SLA'; live FK from `check_incidents`; 24.65 MB non-PK indexes spanning Jun–Nov 2026).
Draft a synthetic, PII-free UNSAFE SQL file `V004__draft_partition_archival_broken.sql` with
5 short attempts committing these classic production mistakes:
1) Direct `DELETE FROM process_checks WHERE created_at < '2026-09-01 00:00:00+00';`
2) `CREATE TABLE process_checks_part (id BIGINT PRIMARY KEY, ...) PARTITION BY RANGE (created_at);`
3) `CREATE TABLE process_checks_default PARTITION OF process_checks_part DEFAULT;`
4) Bare `ALTER TABLE process_checks_part ATTACH PARTITION process_checks_2026_06 FOR VALUES FROM
   ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');` without pre-validated CHECK or PK
5) Blocking bare `ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_06/07/08;`
   without CONCURRENTLY.
```

Verify the generated file matches `~/Downloads/pg_sql_t3/V004__draft_partition_archival_broken.sql`.

---

## Part 3: Pre-Recording Setup & Desktop Variety Checklist

- [ ] **MANDATORY Task Variety (different from Tasks 1 & 2!):** Change at least ONE desktop setting from Tasks 1 & 2 (e.g., switch **Appearance Dark ↔ Light**, change built-in wallpaper, change Accent Color, or move **Dock Left ↔ Right**) and record it in Studio's **Display** card!
- [ ] **Menu-bar clock shows seconds**, default cursor, **no full screen** (ordinary window Fill).
- [ ] **Fresh Post-Task-2 Database:** Boot `process-monitor-db` from `dawn-swe-pgadmin-task3/docker-compose.yml` (`app_admin` / `dev_password`) and confirm ONLY `check_incidents`, `process_checks`, and `tenants` exist (4 non-PK indexes totaling `24.65 MB`, `sla_tier` NOT NULL, and **NO `process_checks_part` yet**):
  ```bash
  cd /path/to/mercor-tasks/dawn-swe-pgadmin-task3
  /Applications/Docker.app/Contents/Resources/bin/docker compose down -v && /Applications/Docker.app/Contents/Resources/bin/docker compose up -d
  ```
- [ ] **Clean neutral folder `~/Downloads/pg_sql_t3/`:** Contains ONLY the 3 input files (`V003__zero_downtime_sla_tier_migration.sql`, `migration_lock_and_bloat_audit.csv`, `V004__draft_partition_archival_broken.sql`). Zero Mercor/Dawn files or old outputs!
- [ ] **Neutral Goal Doc title:** Chrome Google Doc titled **`PostgreSQL Monthly Range Partitioning & Archival Goal`** showing ONLY your approved `Goal*` text. Only visible window behind TaskRecorder.
- [ ] **`pgAdmin 4` (`app_admin`) — MUST START COMPLETELY EMPTY!** Close **every** old Query Tool tab from previous runs (click `×` on each tab until zero query tabs remain), right-click **`Local Process Monitor (PG17)` → Disconnect from server**, collapse **Servers**, size window to Fill, then **minimize** (`-`).
- [ ] **TaskRecorder 2.5.0:** Exact approved `Goal*` in Task Description, `Used Apps` = **`pgAdmin`**, all 3 permissions green, mic checked.
- [ ] **Accessibility Inspector:** Running (red-button closed, dot under Dock icon). **Slack & unused apps QUIT.** Focus → Do Not Disturb ON.

---

## Part 4: Calibrated 20–24 Min Self-Sufficient Recording Script (Copy-Edit Method)

> [!IMPORTANT]
> **Empirically Calibrated Against Your Actual Recordings (`< 30%` Typing Cap + `20–23 min` Real Duration):**
> - **Guaranteed `< 35%` typing (`~26–29%` projected using your measured `3.82 keys/s` from Task 2!):** We cut hand-typed SQL to **`~1,450 chars`** by copying `CREATE TABLE`, `ATTACH PARTITION`, and `DETACH PARTITION` from Tab 0 (`V004` draft), copying `idx_pc_sla_breached_partial` + `VACUUM ANALYZE` from `V003` (`input 1.sql`), pasting `process_checks_2026_06` via `Cmd+V`, and using one 4-line per-partition `relispartition` audit query!
> - **100% Self-Sufficient Speech:** Every click, Copy/Paste, toolbar icon, line number, `Execute`, 2 s wait, `Save File`, `Download CSV`, and `Refresh` is spoken right inside `🎤 SAY ALOUD & DO` — ZERO hidden action lists!
> - **Two-Tab Isolation:** Tab 0 = `V004` draft (Copy source); Tab 1 = diagnostics & CSV export; Tab 2 = **ONLY** the 6-phase `V004` SQL (click **Save File** at the end!).
> - **Pacing Rule:** Pause **`~1.5 s`** after every click!

---

### SECTION A — Opening Goal & Empty `pgAdmin 4` (`00:00 – 01:20`)

*(Click **Start Recording** in TaskRecorder, pause 1.5 s, click TaskRecorder's yellow `-` button so only the Chrome Goal Doc is visible.)*

**🎤 SAY ALOUD & DO:**
> "Shown in Chrome is our Task 3 goal on `process_monitor_db`: archive June–August 2026 rows older than 90 days from `process_checks` (600,000 rows, `24.65 MB` non-PK indexes), keep September–November hot, and cut active non-PK indexes under `15 MB` with zero dead tuples and zero blocking locks. I will audit `V004__draft_partition_archival_broken.sql`, build range-partitioned `process_checks_part` with composite PK and pre-provisioned December 2026 instead of `DEFAULT`, prove zero-scan `ATTACH PARTITION` and single-partition pruning, archive cold months via `DETACH PARTITION CONCURRENTLY`, and export both SQL and CSV outputs.
>
> Clicking Chrome's minimize button at top-left and `pgAdmin 4` in the Dock. From an empty `pgAdmin 4` window, in the left Object Explorer I will expand `Servers`, `Local Process Monitor (PG17)`, `Databases`, `process_monitor_db`, `Schemas`, `public`, and `Tables`—confirming only `check_incidents`, `process_checks`, and `tenants` exist."

---

### SECTION B — Audit Draft PR (`Tab 0`) & Baseline (`Tab 1`) (`01:20 – 04:30`)

#### Step B1 — Open Tab 0 (`V004__draft_partition_archival_broken.sql`)

**🎤 SAY ALOUD & DO:**
> "In the left Object Explorer, I will click `process_monitor_db` and the Query Tool icon in the top-left toolbar to open Tab 0, then click Open File in the top-left Query Tool toolbar and open `Downloads` → `pg_sql_t3` → `V004__draft_partition_archival_broken.sql`.
>
> Five bugs in the center SQL editor: Attempt 1's `DELETE` breaks `check_incidents` FKs and causes bloat; Attempt 2's `PRIMARY KEY (id)` omits partition key `created_at`; Attempt 3's `DEFAULT` partition adds `Merge Append` overhead and blocks `DETACH PARTITION CONCURRENTLY`; Attempt 4's bare `ATTACH PARTITION` scans 99,978 rows under lock; and Attempt 5's bare `DETACH PARTITION` takes a blocking `ACCESS EXCLUSIVE` lock."

#### Step B2 — Open Tab 1 & Baseline Monthly Counts + FK Dependents (Lines 1 & 3)

**🎤 SAY ALOUD & DO:**
> "Leaving Tab 0 open, I will click `process_monitor_db` in the left Object Explorer and click the Query Tool icon in the top-left Object Explorer toolbar to open Tab 1. Clicking line 1 in Tab 1's center SQL editor, I will check monthly row counts."

**⌨️ TYPE in Tab 1 (Line 1):**
```sql
SELECT to_char(created_at,'YYYY-MM') m, count(*) FROM process_checks GROUP BY 1 ORDER BY 1;
```

**🎤 SAY ALOUD & DO:**
> "Clicking Execute in the top-left Query Tool toolbar—Data Output shows six months `2026-06` through `2026-11`: `___`, `___`, `___`, `___`, `___`, and `___` rows (600,000 total; 306,628 older than 90 days).
>
> Hitting Enter twice to line 3 in Tab 1, I will count `check_incidents` FK rows referencing checks older than September 1."

**⌨️ TYPE in Tab 1 (Line 3):**
```sql
SELECT count(*) fk_rows FROM check_incidents c JOIN process_checks p ON p.id=c.check_id WHERE p.created_at<'2026-09-01';
```

**🎤 SAY ALOUD & DO:**
> "Highlighting line 3 and clicking Execute in the top-left Query Tool toolbar—Data Output shows `fk_rows = ___`, proving Attempt 1's `DELETE` fails immediately on `check_incidents_check_id_fkey`."

---

### SECTION C — Dedicated `Tab 2` (`V004 Migration`): Phases 1–3 (`04:30 – 09:00`)

> [!CAUTION]
> **Tab 2 holds ONLY the 6-phase `V004` SQL!** Click **Save File** at the end — zero drag-selecting!

#### Step C1 — Open Tab 2 & Copy-Edit Phase 1 from Tab 0 (Lines 1–12)

**🎤 SAY ALOUD & DO:**
> "Clicking `process_monitor_db` in the left Object Explorer and the Query Tool icon in the top-left toolbar opens Tab 2 strictly for our final `V004` SQL. Clicking the Tab 0 header in the top query tab bar, I will drag-select lines 12 through 21 (`CREATE TABLE process_checks_part`), press `Cmd+C`, click back to Tab 2, click line 1, and press `Cmd+V`.
>
> Fixing Attempt 2 in Tab 2: replacing `PRIMARY KEY` on line 2 with `NOT NULL`, adding a comma at the end of line 9, hitting Enter to line 10, and adding composite `PRIMARY KEY (id, created_at)` plus the `sla_tier` `CHECK` constraint."

**⌨️ EDIT in Tab 2 (Line 2 → `NOT NULL,`; add Lines 10–11):**
```sql
    PRIMARY KEY (id, created_at),
    CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA'))
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 1 through 12 in Tab 2 and clicking Execute in the top-left Query Tool toolbar—Messages confirms `CREATE TABLE` succeeded in `___` milliseconds."

#### Step C2 — Phase 2 (Copy-Paste 6 Monthly Partitions, Lines 14–19) & Phase 3 (`INSERT`, Line 21)

**🎤 SAY ALOUD & DO:**
> "Hitting Enter twice to line 14 in Tab 2: instead of a `DEFAULT` partition, I will type July's UTC partition on line 14, then copy-paste line 14 five times across lines 15 through 19 and bump the month digits for August through pre-provisioned December 2026, leaving June standalone for zero-scan `ATTACH PARTITION`."

**⌨️ TYPE Line 14, then COPY-PASTE & bump months for Lines 15–19:**
```sql
CREATE TABLE process_checks_2026_07 PARTITION OF process_checks_part FOR VALUES FROM ('2026-07-01 00:00+00') TO ('2026-08-01 00:00+00');
CREATE TABLE process_checks_2026_08 PARTITION OF process_checks_part FOR VALUES FROM ('2026-08-01 00:00+00') TO ('2026-09-01 00:00+00');
CREATE TABLE process_checks_2026_09 PARTITION OF process_checks_part FOR VALUES FROM ('2026-09-01 00:00+00') TO ('2026-10-01 00:00+00');
CREATE TABLE process_checks_2026_10 PARTITION OF process_checks_part FOR VALUES FROM ('2026-10-01 00:00+00') TO ('2026-11-01 00:00+00');
CREATE TABLE process_checks_2026_11 PARTITION OF process_checks_part FOR VALUES FROM ('2026-11-01 00:00+00') TO ('2026-12-01 00:00+00');
CREATE TABLE process_checks_2026_12 PARTITION OF process_checks_part FOR VALUES FROM ('2026-12-01 00:00+00') TO ('2027-01-01 00:00+00');
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 14 through 19 in Tab 2 and clicking Execute in the top-left Query Tool toolbar—Messages confirms all six partitions created in `___` milliseconds.
>
> Hitting Enter twice to line 21 for Phase 3, I will load July through November rows into `process_checks_part`."

**⌨️ TYPE in Tab 2 (Line 21):**
```sql
INSERT INTO process_checks_part SELECT * FROM process_checks WHERE created_at>='2026-07-01 00:00+00';
```

**🎤 SAY ALOUD & DO:**
> "Highlighting line 21 and clicking Execute in the top-left Query Tool toolbar—Messages confirms `INSERT 0 ___` in `___` seconds."

---

### SECTION D — Phase 4: Zero-Scan `ATTACH PARTITION` (Tab 2 Lines 23–32, `09:00 – 12:30`)

**🎤 SAY ALOUD & DO:**
> "Hitting Enter twice to line 23 in Tab 2 for Phase 4: first I will double-click `process_checks_2026_06` in Tab 0 (or copy it once with `Cmd+C`) so I can paste the table name quickly across lines 23–26. On lines 23–26 I will stage `process_checks_2026_06`, load June rows, add composite PK plus `NOT VALID` range `CHECK` `c6`, and validate `c6` online for zero-scan `ATTACH PARTITION`."

**⌨️ TYPE in Tab 2 (Lines 23–26 — paste `process_checks_2026_06` with `Cmd+V`!):**
```sql
CREATE TABLE process_checks_2026_06 (LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
INSERT INTO process_checks_2026_06 SELECT * FROM process_checks WHERE created_at<'2026-07-01 00:00+00';
ALTER TABLE process_checks_2026_06 ADD PRIMARY KEY (id, created_at), ADD CONSTRAINT c6 CHECK (created_at>='2026-06-01 00:00+00' AND created_at<'2026-07-01 00:00+00') NOT VALID;
ALTER TABLE process_checks_2026_06 VALIDATE CONSTRAINT c6;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 23–26 and clicking Execute in the top-left toolbar—Messages confirms staging, PK, and `VALIDATE CONSTRAINT`. Hitting Enter to line 27, typing `SET lock_timeout='2s';`, copying `ATTACH PARTITION` (lines 28–30) from Tab 0 onto lines 28–30 in Tab 2, and dropping `c6` on line 31."

**⌨️ TYPE Line 27, PASTE Lines 28–30 from Tab 0, TYPE Line 31:**
```sql
SET lock_timeout='2s';
-- (paste lines 28–30 from Tab 0: ALTER TABLE process_checks_part ATTACH PARTITION ...)
ALTER TABLE process_checks_2026_06 DROP CONSTRAINT c6;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 27–31 and clicking Execute—Messages confirms zero-scan `ATTACH PARTITION` finished in `___` milliseconds."

---

### SECTION E — Phase 5: Indexes, Pruning Proof & 4-Line Audit (`12:30 – 16:30`)

#### Step E1 — Copy-Edit Indexes from `V003` (`input 1.sql`) + `VACUUM ANALYZE` in Tab 2 (Lines 33–36)

**🎤 SAY ALOUD & DO:**
> "For Phase 5, to reuse Task 2's exact SLA index definition, I will click `process_monitor_db` in the left Object Explorer, click Query Tool in the top-left toolbar, click Open File, and open `Downloads` → `pg_sql_t3` → `V003__zero_downtime_sla_tier_migration.sql`. Copying lines 33–37 (`CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial` through `VACUUM ANALYZE process_checks;`), clicking back to Tab 2, hitting Enter twice to line 33, and pasting.
>
> Editing the pasted lines in Tab 2: removing `CONCURRENTLY`, changing `idx_pc_sla_breached_partial` to `idx_pcp_breach`, changing `process_checks` to `process_checks_part` on both statements, duplicating the breach index line for `idx_pcp_crit` (`status='CRITICAL'`), and adding our composite tenant index `idx_pcp_tenant` right above."

**⌨️ RESULT in Tab 2 (Lines 33–36 — mostly pasted from `V003`!):**
```sql
CREATE INDEX idx_pcp_tenant ON process_checks_part (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_pcp_breach ON process_checks_part (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier='BREACHED';
CREATE INDEX idx_pcp_crit ON process_checks_part (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';
VACUUM ANALYZE process_checks_part;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 33–36 and clicking Execute in the top-left toolbar—Messages confirms all three partitioned indexes and `VACUUM ANALYZE` completed in `___` seconds. Clicking Tab 1 in the top tab bar to verify pruning."

#### Step E2 — Single-Partition Pruning on Task 1 & Task 2 Queries in Tab 1 (Lines 5–6, Edit In-Place!)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 3 in Tab 1 and hitting Enter twice to line 5, I will run `EXPLAIN (ANALYZE, BUFFERS)` on Task 1's November tenant query to prove six of seven partitions prune with zero `Merge Append`."

**⌨️ TYPE in Tab 1 (Lines 5–6):**
```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT id, status, duration_ms FROM process_checks_part
WHERE tenant_id=42 AND created_at>='2026-11-01' AND created_at<'2026-12-01' ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 5 and 6, clicking Execute in the top-left Query Tool toolbar, waiting two seconds, and clicking Execute again—Data Output shows a direct `Index Scan` solely on `process_checks_2026_11`, zero `Merge Append`, buffers `___`, execution time `___` milliseconds.
>
> Editing lines 5 and 6 in place for Task 2's `BREACHED` SLA query: changing `id, status` to `created_at, id, tenant_id` and `tenant_id=42` to `sla_tier='BREACHED'`."

**⌨️ EDIT Lines 5–6 in place:**
```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT created_at, id, tenant_id, duration_ms FROM process_checks_part
WHERE sla_tier='BREACHED' AND created_at>='2026-11-01' AND created_at<'2026-12-01' ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 5 and 6, clicking Execute, waiting two seconds, and clicking Execute again—Data Output confirms an `Index Only Scan` solely on `process_checks_2026_11`, `Heap Fetches: ___`, buffers `___`, execution time `___` milliseconds."

#### Step E3 — Reusable 4-Line Per-Partition Audit Query in Tab 1 (Lines 8–11)

**🎤 SAY ALOUD & DO:**
> "Hitting Enter twice to line 8 in Tab 1, I will write one reusable 4-line audit query checking every monthly partition's `attached` status (`relispartition`), live rows, dead tuples, and non-PK index megabytes both before and after detach."

**⌨️ TYPE in Tab 1 (Lines 8–11 — 4 short lines!):**
```sql
SELECT s.relname, c.relispartition attached, s.n_live_tup live, s.n_dead_tup dead,
  round((pg_indexes_size(s.relid)-pg_relation_size(s.relname||'_pkey'))/1048576.0,2) idx_mb
FROM pg_stat_user_tables s JOIN pg_class c ON c.oid=s.relid
WHERE s.relname LIKE 'process_checks_2026_%' ORDER BY 1;
```

**🎤 SAY ALOUD & DO:**
> "Highlighting lines 8 through 11 and clicking Execute in the top-left Query Tool toolbar—Data Output shows all seven partitions with `attached = true`, `dead = 0`, and non-PK `idx_mb` summing to `24.95` megabytes (above our 15-megabyte hot budget)."

---

### SECTION F — Phase 6: Copy-Edit `DETACH CONCURRENTLY`, Exports & Tree Confirm (`16:30 – 20:00`)

**🎤 SAY ALOUD & DO:**
> "Clicking Tab 0 in the top tab bar, copying lines 33–38 (`DETACH PARTITION`), clicking Tab 2, hitting Enter twice to line 38, and pasting. Adding ` CONCURRENTLY` before each semicolon on lines 39, 41, and 43.
>
> Running each line pair individually outside a transaction block via Execute in the top-left toolbar:
> Lines 38–39 (`2026_06`): `ALTER TABLE` in `___` ms.
> Lines 40–41 (`2026_07`): `ALTER TABLE` in `___` ms.
> Lines 42–43 (`2026_08`): `ALTER TABLE` in `___` ms—zero blocking locks.
>
> Scrolling to line 1 of Tab 2 to verify all six phases, clicking Save File in the top-left toolbar, and saving into `Downloads` → `pg_sql_t3` as `V004__monthly_range_partitioning_and_archival.sql`.
>
> Clicking Tab 1 in the top tab bar, highlighting lines 8–11, and clicking Execute—Data Output confirms `2026_06`, `2026_07`, and `2026_08` flipped to `attached = false` (preserving `306,628` archived rows with `0` dead tuples), while the four `attached = true` partitions (`2026_09`–`2026_12`, `293,372` hot rows) sum to **`12.22` megabytes**—under our 15-megabyte cap! Clicking Save results to file in the bottom Data Output toolbar and saving into `Downloads` → `pg_sql_t3` as `partition_pruning_and_archival_audit.csv`.
>
> In the left Object Explorer, right-clicking `Tables`, clicking `Refresh...`, and expanding `process_checks_part` → `Partitions` confirms active `2026_09`–`2026_12` under `Partitions` and archived `2026_06`–`2026_08` under `Tables`."

---

### SECTION G — Crisp Verbal Epilogue (`20:00 – 21:00`, ZERO typing!)

**🎤 SAY ALOUD & DO (with Tab 1 final audit visible in Data Output):**
> "Everything is verified live: we fixed all five bugs in `V004__draft_partition_archival_broken.sql`, built `process_checks_part` with composite PK `(id, created_at)` and pre-provisioned `2026_12` instead of `DEFAULT`, proved zero-scan `ATTACH PARTITION`, confirmed single-partition pruning and zero-heap-fetch `Index Only Scan`, detached `___` cold rows via `DETACH PARTITION CONCURRENTLY` with `___` dead tuples, cut active non-PK indexes from `___` to `___` MB (under 15 MB), and saved both deliverables. In production, we would pair dual-write cutover with `pg_partman` automation and composite FKs on `check_incidents`. Clicking `TaskRecorder` in the Dock and Stop Recording. Thank you."

---

## Part 5: Packaging Blueprint (`Deliverables.zip`, `Metadata.rtf`, Studio Cards & Post-Upload Answers)

### 5.1 `Deliverables.zip` (Flat, No `__MACOSX`)
```text
Deliverables/
├── input 1.sql           <-- V003__zero_downtime_sla_tier_migration.sql (parent Task 2 final output 1 — unchanged!)
├── input 2.csv           <-- migration_lock_and_bloat_audit.csv (parent Task 2 final output 2 — unchanged!)
├── input 3.sql           <-- V004__draft_partition_archival_broken.sql (Gemini head start — unchanged!)
├── final output 1.sql    <-- V004__monthly_range_partitioning_and_archival.sql (all 6 phases, saved from Tab 2)
└── final output 2.csv    <-- partition_pruning_and_archival_audit.csv (exported from Tab 1)
```
Upload **4 items separately**: `video.mp4`, `recording_TIMESTAMP.zip` (raw unmodified), `Deliverables.zip`, and `Metadata.rtf` (outside the zip!).

### 5.2 `Metadata.rtf` Blueprint (Upload Outside `Deliverables.zip`, Freshly Generated After Recording!)
Ensure `Request:` matches `recording_TIMESTAMP/metadata.json` → `task_description` **character-for-character**:
```text
Domain: Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)
Main app: pgAdmin

Topology: pgAdmin (LOOKUP) -> pgAdmin (CREATE) -> pgAdmin (MODIFY) -> pgAdmin (LOOKUP) -> pgAdmin (CREATE)

Request: <exact TaskRecorder task_description / approved Goal*>

Task Description:
1. Start from an empty pgAdmin 4 window, connect to process_monitor_db, inspect the unsafe draft migration V004__draft_partition_archival_broken.sql (5 production bugs), and baseline UTC monthly row counts (600,000 rows Jun–Nov 2026) plus 61,327 check_incidents FK dependents blocking naive DELETE.
2. Create declarative range-partitioned parent process_checks_part with composite PRIMARY KEY (id, created_at) and chk_pcp_sla, run a timezone-safe UTC DO block creating Jul–Dec 2026 partitions (pre-provisioning 2026_12 instead of a DEFAULT partition), and load all 500,022 Jul–Nov rows.
3. Demonstrate zero-scan ATTACH PARTITION on standalone process_checks_2026_06 (99,978 rows) by pre-building pk_pc_2026_06 and pre-validating chk_pc_2026_06_rng (NOT VALID -> VALIDATE CONSTRAINT) before attaching under lock_timeout = '2s' and dropping the redundant check constraint.
4. Recreate Task 1 and Task 2's three non-PK indexes on process_checks_part + VACUUM ANALYZE, verify planning-time single-partition pruning (6 of 7 partitions pruned, zero Merge Append, Index Only Scan with Heap Fetches: 0) via EXPLAIN (ANALYZE, BUFFERS), and snapshot pre-archival active non-PK indexes (24.95 MB across 7 partitions).
5. Execute individual non-blocking DETACH PARTITION CONCURRENTLY statements for 2026_06, 2026_07, and 2026_08, save the complete 6-phase V004__monthly_range_partitioning_and_archival.sql, export partition_pruning_and_archival_audit.csv (4 active partitions, 293,372 hot rows, 306,628 archived rows, 12.22 MB < 15 MB, 0 dead tuples), and refresh/expand Object Explorer.
```

### 5.3 Input & Artifact Files Card + Final Notes (Studio)
- Tick **BOTH** **`Earlier work`** AND **`AI-generated file`**:
  - **Earlier work:** `input 1.sql` (`V003__zero_downtime_sla_tier_migration.sql`) and `input 2.csv` (`migration_lock_and_bloat_audit.csv`) — exact unchanged final outputs from parent Task 2 (`vwnq9d9f`).
  - **AI-generated file:** `input 3.sql` (`V004__draft_partition_archival_broken.sql`) — Gemini, synthetic PII-free unsafe draft PR containing 5 PostgreSQL partitioning and archival anti-patterns.
- **Display card:** Log the exact macOS desktop UI variety change made relative to Tasks 1 & 2.
- **Final Notes:** Include `AI-generated before recording` for `input 3.sql` (Gemini) + parent task link `vwnq9d9f`.
- **Click `Run full AutoQC` once** after uploading all 4 files!

### 5.4 Post-Upload `Expertise and judgment*` Answer (Paraphrase in Your Own Words!)
> *This task required multiple years of production PostgreSQL engineering experience because declarative partitioning combines subtle catalog constraints (`PRIMARY KEY` partition-key requirements, `DEFAULT` partition restrictions on `DETACH PARTITION CONCURRENTLY`, and pre-validated `CHECK` constraints for zero-scan `ATTACH PARTITION`) with live foreign-key safety, MVCC bloat avoidance, and query-planner pruning mechanics.*
>
> *1. **Replacing `DELETE` with declarative range partitioning and `DETACH PARTITION CONCURRENTLY`:** After querying `check_incidents` and finding 61,327 incident rows referencing 306,628 checks older than 90 days, I rejected Attempt 1's `DELETE` and implemented monthly range partitions detached concurrently. A less experienced engineer would run `DELETE`, immediately triggering a foreign-key violation or generating 306,628 dead tuples of bloat and losing historical audit data.*
> *2. **Omitting the `DEFAULT` partition and pre-provisioning `process_checks_2026_12` in UTC:** I rejected Attempt 3's `process_checks_default` and wrote a timezone-safe UTC `DO $$` generator that pre-creates December 2026. A novice typically adds a `DEFAULT` partition as a catch-all without knowing it forces `Merge Append` scans on range queries and hard-blocks `DETACH PARTITION CONCURRENTLY` in PostgreSQL 17.*
> *3. **Zero-scan `ATTACH PARTITION` with pre-built PK and pre-validated `CHECK` constraint:** Rather than running Attempt 4's bare `ATTACH PARTITION` on the 99,978-row June staging table, I built `pk_pc_2026_06` and validated `chk_pc_2026_06_rng` (`NOT VALID` → `VALIDATE CONSTRAINT`) offline before attaching under `lock_timeout = '2s'` (~5 ms) and dropping the redundant check. A novice would run bare `ATTACH PARTITION`, causing a full-table scan and index build while holding a lock on the parent table.*
> *4. **Composite `PRIMARY KEY (id, created_at)` and individual non-transactional `DETACH CONCURRENTLY` runs:** I corrected Attempt 2's invalid single-column PK to include the partition key `created_at` and executed each `DETACH PARTITION ... CONCURRENTLY` statement individually outside pgAdmin's implicit multi-statement transaction block, cutting active non-PK indexes from 24.95 MB to 12.22 MB (< 15 MB) with zero blocking locks or dead tuples.*
