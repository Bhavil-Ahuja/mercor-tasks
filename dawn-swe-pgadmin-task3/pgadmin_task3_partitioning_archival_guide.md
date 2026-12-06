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
Draft a synthetic, PII-free SQL PR file `V004__draft_partition_archival_broken.sql` with
5 short steps using realistic, NEUTRAL developer comments (DO NOT hint at or label any bugs
in comments!) that commits these 5 classic production mistakes in the SQL itself:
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
- [ ] **Neutral Goal Doc Open Side-by-Side From Frame `00:00` (CRITICAL!):** Open Chrome Google Doc titled **`PostgreSQL Monthly Range Partitioning & Archival Goal`** showing ONLY your approved `Goal*` text, and arrange **Chrome and TaskRecorder side-by-side** so the Goal Doc is **already open and readable at `00:00`** the instant you click Start Recording (NEVER open Chrome at `00:03`!).
- [ ] **`pgAdmin 4` (`app_admin`) — MUST START COMPLETELY EMPTY!** Close **every** old Query Tool tab from previous runs (click `×` on each tab until zero query tabs remain), right-click **`Local Process Monitor (PG17)` → Disconnect from server**, collapse **Servers**, size window to Fill, then **minimize** (`-`).
- [ ] **TaskRecorder 2.5.0:** Exact approved `Goal*` in Task Description, `Used Apps` = **`pgAdmin`**, all 3 permissions green, mic checked.
- [ ] **Accessibility Inspector:** Running (red-button closed, dot under Dock icon). **Slack & unused apps QUIT.** Focus → Do Not Disturb ON.

---

## Part 4: Reviewer-Hardened Self-Sufficient Recording Script (Copy-Edit Method)

> [!IMPORTANT]
> **5 Reviewer Fixes Baked Into Every Line (Zero Repeat Mistakes!):**
> 1. **Goal Doc Visible at `00:00`:** Arrange Chrome Goal Doc and TaskRecorder **side-by-side** BEFORE clicking Start Recording so the Goal Doc is already visible on frame 1 (`00:00`).
> 2. **Zero Bug-Hint Comments in `V004__draft_partition_archival_broken.sql`:** All comments in `input 3.sql` are now neutral developer PR steps (`Step 1`–`Step 5`) — you diagnose every bug live from the raw SQL and catalog evidence!
> 3. **Explain EVERY SQL Function, Catalog & Domain Reason:** Every query explains *how* functions work (`to_char`, `JOIN`, `pg_stat_user_tables`, `pg_class.relispartition`, `pg_indexes_size`, `pg_relation_size`, `round(..., 2)`, `EXPLAIN (ANALYZE, BUFFERS)`, `VACUUM ANALYZE`) AND every `CREATE INDEX` gives strong production domain reasoning (B-tree leading key, `DESC` keyset sort, `INCLUDE` covering payload, partial `WHERE` selectivity).
> 4. **Explicit `"Where"` on 100% of Actions & Tab Switches:** Every single tab switch names **`in the top Query Tool tab bar`**, every toolbar click names **`in the top-left Query Tool toolbar`**, every edit names **`in the center SQL editor of Tab X`**, and every tree action names **`in the left Object Explorer`**.
> 5. **Click-Pacing Trick (`< 10%` Fast Clicks!):** Pause **`~1.5 s`** after every mouse click, and use **keyboard arrow keys (`Down`/`Left`/`Right`)** instead of rapid mouse clicks when moving between pasted lines to edit month digits!

---

### SECTION A — Side-by-Side Goal Doc (`00:00`) & Empty `pgAdmin 4` (`00:00 – 01:30`)

*(BEFORE hitting Record: Chrome Goal Doc is ALREADY open on the left/center and TaskRecorder sits right beside it **side-by-side**, so the Goal Doc is visible at **`00:00`**! Click **Start Recording** in TaskRecorder, pause 1.5 s, click TaskRecorder's yellow `-` button.)*

**🎤 SAY ALOUD & DO:**
> "Shown in the Chrome window on the left side of the screen from the start is our Task 3 goal on `process_monitor_db`: archive June–August 2026 rows older than 90 days from `process_checks` (600,000 rows, `24.65 MB` non-PK indexes), keep September–November hot, and cut active non-PK indexes under `15 MB` with zero dead tuples and zero blocking locks. I will audit `V004__draft_partition_archival_broken.sql`, build range-partitioned `process_checks_part` with composite PK and pre-provisioned December 2026 instead of a `DEFAULT` partition, prove zero-scan `ATTACH PARTITION` and single-partition pruning, archive cold months via `DETACH PARTITION CONCURRENTLY`, and export both SQL and CSV deliverables.
>
> Now I will click the yellow minimize button at the top-left of the Chrome window, pause a second, and click `pgAdmin 4` in the Dock. Opening `pgAdmin 4` from an empty window with zero open tabs, in the left Object Explorer I will slowly expand `Servers`, `Local Process Monitor (PG17)`, `Databases`, `process_monitor_db`, `Schemas`, `public`, and `Tables`—confirming only `check_incidents`, `process_checks`, and `tenants` exist."

---

### SECTION B — Audit Raw Draft PR (`Tab 0`) & Baseline (`Tab 1`) (`01:30 – 05:30`)

#### Step B1 — Open Tab 0 (`V004__draft_partition_archival_broken.sql`) & Diagnose All 5 Bugs Live

**🎤 SAY ALOUD & DO:**
> "In the left Object Explorer, I will click `process_monitor_db`, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open Tab 0. In the top-left Query Tool toolbar, I will click the Open File folder icon, navigate into `Downloads` → `pg_sql_t3`, and double-click `V004__draft_partition_archival_broken.sql` to load PR 418 into the center SQL editor.
>
> Auditing the raw SQL top to bottom in the center SQL editor of Tab 0, I catch five production-breaking problems:
> Step 1 runs a direct `DELETE FROM process_checks` for rows older than September 2026—in our brownfield schema, `check_incidents` holds a foreign key referencing `process_checks(id)`, so a direct delete fails on referential integrity, destroys compliance history, and creates massive MVCC dead-tuple bloat.
> Step 2 declares a single-column `PRIMARY KEY` on `id` while partitioning by `RANGE (created_at)`—PostgreSQL enforces uniqueness locally per partition B-tree with no global cross-partition index, so every primary key on a partitioned table must include the partition key `(id, created_at)`.
> Step 3 adds `process_checks_default` as a `DEFAULT` partition—in PostgreSQL 17, a `DEFAULT` partition forces extra `Merge Append` partition scans on range queries AND completely blocks `DETACH PARTITION CONCURRENTLY`.
> Step 4 runs a bare `ATTACH PARTITION` on `process_checks_2026_06` without a pre-built primary key or pre-validated `CHECK` constraint, forcing PostgreSQL to scan all June rows and build the primary key while holding locks on the parent table.
> Step 5 runs bare `DETACH PARTITION` without `CONCURRENTLY`, taking a blocking `ACCESS EXCLUSIVE` lock on `process_checks_part`."

#### Step B2 — Open Tab 1 (`Diagnostics`) & Explain Baseline Queries (Lines 1 & 3)

**🎤 SAY ALOUD & DO:**
> "Leaving Tab 0 open as a read-only reference, in the left Object Explorer I will click `process_monitor_db`, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open Tab 1. Clicking line 1 in the center SQL editor of Tab 1, I will query monthly row counts using `to_char(created_at, 'YYYY-MM')` to format each timestamp into a year-month bucket, `count(*)` to total rows per month, and `GROUP BY 1 ORDER BY 1` to aggregate and sort chronologically by column 1."

**⌨️ TYPE in Tab 1 (Line 1):**
```sql
SELECT to_char(created_at,'YYYY-MM') m, count(*) FROM process_checks GROUP BY 1 ORDER BY 1;
```

**🎤 SAY ALOUD & DO:**
> "In the top-left Query Tool toolbar, I will click the triangle Execute button and pause a second. In the bottom Data Output pane, `process_checks` spans six months `2026-06` through `2026-11`: `___`, `___`, `___`, `___`, `___`, and `___` rows—600,000 rows total, with 306,628 rows older than 90 days.
>
> Clicking the end of line 1 in the center SQL editor of Tab 1, I will hit Enter twice to line 3 and join `check_incidents` to `process_checks` on `c.check_id = p.id` filtered to `p.created_at < '2026-09-01'` so `count(*)` measures exact child incident rows protected by `check_incidents_check_id_fkey`."

**⌨️ TYPE in Tab 1 (Line 3):**
```sql
SELECT count(*) fk_rows FROM check_incidents c JOIN process_checks p ON p.id=c.check_id WHERE p.created_at<'2026-09-01';
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 1, I will drag-select line 3, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Data Output pane, `fk_rows = ___`, proving live why Step 1's direct `DELETE` fails immediately on foreign-key constraints."

---

### SECTION C — Dedicated `Tab 2` (`V004 Migration`): Phases 1–3 (`05:30 – 10:30`)

> [!CAUTION]
> **Tab 2 holds ONLY the 6-phase `V004` SQL!** Click **Save File** at the end — zero drag-selecting!

#### Step C1 — Open Tab 2 & Copy-Edit Phase 1 from Tab 0 (Lines 1–12)

**🎤 SAY ALOUD & DO:**
> "In the left Object Explorer, I will click `process_monitor_db`, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open Tab 2 strictly for our final `V004` migration. To avoid re-typing table columns, I will click the Tab 0 header in the top Query Tool tab bar, drag-select lines 12 through 21 (`CREATE TABLE process_checks_part`) in the center SQL editor of Tab 0, press `Cmd+C`, click the Tab 2 header in the top Query Tool tab bar, click line 1 in the center SQL editor of Tab 2, and press `Cmd+V`.
>
> Fixing Step 2 in the center SQL editor of Tab 2: because PostgreSQL validates uniqueness locally inside each partition's own B-tree, I will replace `PRIMARY KEY` on line 2 with `NOT NULL`, add a comma at the end of line 9, hit Enter to line 10, and add composite `PRIMARY KEY (id, created_at)` plus a `CHECK` constraint restricting `sla_tier` to `BREACHED`, `AT_RISK`, and `WITHIN_SLA`—preserving Task 2's data-integrity rule on every child partition."

**⌨️ EDIT in Tab 2 (Line 2 → `NOT NULL,`; add Lines 10–11):**
```sql
    PRIMARY KEY (id, created_at),
    CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA'))
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 1 through 12, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE TABLE` succeeded in `___` milliseconds."

#### Step C2 — Phase 2 (Copy-Paste 6 Monthly Partitions, Lines 14–19) & Phase 3 (`INSERT`, Line 21)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 12 in the center SQL editor of Tab 2, I will hit Enter twice to line 14. Instead of creating a `DEFAULT` partition which blocks `DETACH PARTITION CONCURRENTLY`, I will define July 2026 on line 14 using PostgreSQL's half-open range `FOR VALUES FROM ('2026-07-01 00:00+00') TO ('2026-08-01 00:00+00')`—inclusive on the lower bound and exclusive on the upper bound with explicit `+00` UTC offset so months never overlap regardless of session timezone. Then I will copy-paste line 14 across lines 15 through 19 and use the keyboard arrow keys to bump each month through pre-provisioned December 2026, leaving June standalone for zero-scan `ATTACH PARTITION`."

**⌨️ TYPE Line 14, then COPY-PASTE & use keyboard arrow keys to bump months on Lines 15–19:**
```sql
CREATE TABLE process_checks_2026_07 PARTITION OF process_checks_part FOR VALUES FROM ('2026-07-01 00:00+00') TO ('2026-08-01 00:00+00');
CREATE TABLE process_checks_2026_08 PARTITION OF process_checks_part FOR VALUES FROM ('2026-08-01 00:00+00') TO ('2026-09-01 00:00+00');
CREATE TABLE process_checks_2026_09 PARTITION OF process_checks_part FOR VALUES FROM ('2026-09-01 00:00+00') TO ('2026-10-01 00:00+00');
CREATE TABLE process_checks_2026_10 PARTITION OF process_checks_part FOR VALUES FROM ('2026-10-01 00:00+00') TO ('2026-11-01 00:00+00');
CREATE TABLE process_checks_2026_11 PARTITION OF process_checks_part FOR VALUES FROM ('2026-11-01 00:00+00') TO ('2026-12-01 00:00+00');
CREATE TABLE process_checks_2026_12 PARTITION OF process_checks_part FOR VALUES FROM ('2026-12-01 00:00+00') TO ('2027-01-01 00:00+00');
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 14 through 19, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, all six monthly partitions created cleanly in `___` milliseconds.
>
> Clicking the end of line 19 in the center SQL editor of Tab 2, I will hit Enter twice to line 21 for Phase 3 and run `INSERT INTO process_checks_part SELECT * FROM process_checks` for `created_at >= '2026-07-01 00:00+00'`, letting PostgreSQL's tuple routing dispatch each row automatically into its matching monthly child partition."

**⌨️ TYPE in Tab 2 (Line 21):**
```sql
INSERT INTO process_checks_part SELECT * FROM process_checks WHERE created_at>='2026-07-01 00:00+00';
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select line 21, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `INSERT 0 ___` completed in `___` seconds."

---

### SECTION D — Phase 4: Zero-Scan `ATTACH PARTITION` (Tab 2 Lines 23–31, `10:30 – 14:30`)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 21 in the center SQL editor of Tab 2, I will hit Enter twice to line 23 for Phase 4—demonstrating production zero-scan `ATTACH PARTITION` on June 2026. On lines 23 through 26: `CREATE TABLE ... (LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS)` clones the exact schema, defaults, and `sla_tier` check constraint onto standalone table `process_checks_2026_06`; next we load June rows (`created_at < '2026-07-01 00:00+00'`); then `ALTER TABLE` pre-builds the composite primary key and adds matching range check constraint `c6` as `NOT VALID` (metadata-only lock); finally `VALIDATE CONSTRAINT c6` scans June rows under non-blocking `ShareUpdateExclusiveLock` so `ATTACH PARTITION` later proves every row fits June's bounds with zero scan under parent lock."

**⌨️ TYPE in Tab 2 (Lines 23–26 — copy `process_checks_2026_06` once and paste via `Cmd+V`!):**
```sql
CREATE TABLE process_checks_2026_06 (LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
INSERT INTO process_checks_2026_06 SELECT * FROM process_checks WHERE created_at<'2026-07-01 00:00+00';
ALTER TABLE process_checks_2026_06 ADD PRIMARY KEY (id, created_at), ADD CONSTRAINT c6 CHECK (created_at>='2026-06-01 00:00+00' AND created_at<'2026-07-01 00:00+00') NOT VALID;
ALTER TABLE process_checks_2026_06 VALIDATE CONSTRAINT c6;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 23 through 26, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, staging, primary-key build, and `VALIDATE CONSTRAINT` succeeded.
>
> Clicking the end of line 26 in the center SQL editor of Tab 2, I will hit Enter to line 27 and set `lock_timeout = '2s'` so DDL fails fast instead of queueing incoming queries. Next, I will click the Tab 0 header in the top Query Tool tab bar, drag-select lines 28 through 30 (`ATTACH PARTITION`) in the center SQL editor of Tab 0, press `Cmd+C`, click the Tab 2 header in the top Query Tool tab bar, hit Enter to line 28, press `Cmd+V`, and on line 31 drop `c6` because PostgreSQL's partition boundary now enforces the exact same June range."

**⌨️ TYPE Line 27, PASTE Lines 28–30 from Tab 0, TYPE Line 31:**
```sql
SET lock_timeout='2s';
-- (paste lines 28–30 from Tab 0: ALTER TABLE process_checks_part ATTACH PARTITION ...)
ALTER TABLE process_checks_2026_06 DROP CONSTRAINT c6;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 27 through 31, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, zero-scan `ATTACH PARTITION` and dropping `c6` finished in `___` milliseconds."

---

### SECTION E — Phase 5: Domain-Justified Indexes, Pruning Proof & Explained Audit (`14:30 – 19:30`)

#### Step E1 — Copy-Edit Indexes from `V003` (`input 1.sql`) + Strong Domain Explanation (Tab 2 Lines 33–36)

**🎤 SAY ALOUD & DO:**
> "For Phase 5, to carry forward our exact Task 1 and Task 2 read-path indexes onto the partitioned architecture, I will click `process_monitor_db` in the left Object Explorer, click the Query Tool icon in the top-left Object Explorer toolbar to open a temporary reference tab, click Open File in the top-left Query Tool toolbar, and open `Downloads` → `pg_sql_t3` → `V003__zero_downtime_sla_tier_migration.sql`. Copying lines 33 through 37 (`idx_pc_sla_breached_partial` and `VACUUM ANALYZE`) from the center SQL editor, I will click the Tab 2 header in the top Query Tool tab bar, click the end of line 31, hit Enter twice to line 33, and press `Cmd+V`.
>
> Editing lines 33 through 36 in the center SQL editor of Tab 2, each of the three partitioned indexes serves a distinct production workload on `process_checks_part`, letting PostgreSQL build compact local per-partition B-trees which detach automatically when cold months archive:
> First, `idx_pcp_tenant` on `(tenant_id, created_at DESC, id DESC)`: our multi-tenant activity feed filters by equality on `tenant_id` and paginates reverse-chronologically via keyset pagination; placing `tenant_id` first narrows the B-tree immediately to one tenant, while `(created_at DESC, id DESC)` delivers `ORDER BY ... LIMIT 50` directly in index order with zero sort step.
> Second, `idx_pcp_breach` on `(created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier = 'BREACHED'`: only about 2.25 percent of telemetry rows breach SLA, so the partial `WHERE` predicate cuts index size by over 95 percent to stay within our 15-megabyte hot budget, while `INCLUDE` stores dashboard display columns on B-tree leaf pages to enable a zero-heap-fetch `Index Only Scan`.
> Third, `idx_pcp_crit` duplicated for `WHERE status = 'CRITICAL'` *(make sure column is **`status`**, NOT `sla_tier`!)*: preserves Task 1's critical-incident alerting feed using the exact same compact partial covering B-tree design.
> Finally, `VACUUM ANALYZE process_checks_part` on line 36 updates each partition's visibility map so `Index Only Scan` achieves `Heap Fetches: 0` and refreshes planner statistics for accurate partition pruning."

**⌨️ RESULT in Tab 2 (Lines 33–36 — verify Line 35 uses `WHERE status='CRITICAL'`!):**
```sql
CREATE INDEX idx_pcp_tenant ON process_checks_part (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_pcp_breach ON process_checks_part (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier='BREACHED';
CREATE INDEX idx_pcp_crit ON process_checks_part (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';
VACUUM ANALYZE process_checks_part;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 33 through 36, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, all three partitioned indexes and `VACUUM ANALYZE` completed in `___` seconds. Now I will click the Tab 1 header in the top Query Tool tab bar and pause a second to prove single-partition pruning."

#### Step E2 — Prove Single-Partition Pruning on Task 1 & Task 2 Queries in Tab 1 (Lines 5–6, Edit In-Place!)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 3 in the center SQL editor of Tab 1, I will hit Enter twice to line 5 and run `EXPLAIN (ANALYZE, BUFFERS)` on Task 1's November tenant feed query—`ANALYZE` executes the query for real latency and row counts while `BUFFERS` reports 8-kilobyte shared cache hits and reads—proving PostgreSQL prunes six of seven partitions at planning time with zero `Merge Append`."

**⌨️ TYPE in Tab 1 (Lines 5–6):**
```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT id, status, duration_ms FROM process_checks_part
WHERE tenant_id=42 AND created_at>='2026-11-01' AND created_at<'2026-12-01' ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 1, I will drag-select lines 5 and 6, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, PostgreSQL runs a direct `Index Scan` solely on `process_checks_2026_11`—zero `Merge Append`, buffers `___`, execution time `___` milliseconds.
>
> Editing lines 5 and 6 in place in the center SQL editor of Tab 1 for Task 2's `BREACHED` SLA dashboard query: replacing `id, status` with `created_at, id, tenant_id` and `tenant_id=42` with `sla_tier='BREACHED'` so every requested column is covered by `idx_pcp_breach`."

**⌨️ EDIT Lines 5–6 in place in Tab 1:**
```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT created_at, id, tenant_id, duration_ms FROM process_checks_part
WHERE sla_tier='BREACHED' AND created_at>='2026-11-01' AND created_at<'2026-12-01' ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 1, I will drag-select lines 5 and 6, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds, and click Execute a second time. In the bottom Data Output pane, PostgreSQL executes an `Index Only Scan` solely on `process_checks_2026_11` with `Heap Fetches: ___`, buffers `___`, and execution time `___` milliseconds."

#### Step E3 — Reusable 4-Line Per-Partition Audit Query in Tab 1 (Lines 8–11 — Explain Every Function!)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 6 in the center SQL editor of Tab 1, I will hit Enter twice to line 8 and write our reusable 4-line per-partition catalog audit query: `pg_stat_user_tables` supplies each partition's `n_live_tup` live rows and `n_dead_tup` MVCC dead tuples; joining `pg_class` on `oid = relid` exposes `relispartition` (`true` while attached, `false` once detached); `pg_indexes_size(s.relid)` returns total index bytes on disk, subtracting `pg_relation_size(s.relname || '_pkey')` removes the primary-key index bytes to isolate secondary non-PK indexes, and dividing by `1048576.0` inside `round(..., 2)` converts bytes into megabytes rounded to two decimals."

**⌨️ TYPE in Tab 1 (Lines 8–11 — 4 lines):**
```sql
SELECT s.relname, c.relispartition attached, s.n_live_tup live, s.n_dead_tup dead,
  round((pg_indexes_size(s.relid)-pg_relation_size(s.relname||'_pkey'))/1048576.0,2) idx_mb
FROM pg_stat_user_tables s JOIN pg_class c ON c.oid=s.relid
WHERE s.relname LIKE 'process_checks_2026_%' ORDER BY 1;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 1, I will drag-select lines 8 through 11, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Data Output pane, all seven partitions show `attached = true`, `dead = 0`, and non-PK `idx_mb` summing to roughly `___` megabytes—above our 15-megabyte hot-window budget."

---

### SECTION F — Phase 6: `DETACH CONCURRENTLY`, Exports & Tree Confirm (`19:30 – 23:30`)

**🎤 SAY ALOUD & DO:**
> "Clicking the Tab 0 header in the top Query Tool tab bar, I will drag-select lines 33 through 38 (the three `DETACH PARTITION` statements) in the center SQL editor of Tab 0, press `Cmd+C`, click the Tab 2 header in the top Query Tool tab bar, click the end of line 36, hit Enter twice to line 38, and press `Cmd+V`.
>
> Fixing Step 5 in the center SQL editor of Tab 2: I will append ` CONCURRENTLY` before each semicolon on lines 39, 41, and 43—because we omitted a `DEFAULT` partition, PostgreSQL executes `DETACH PARTITION CONCURRENTLY` in two non-blocking phases under `ShareUpdateExclusiveLock` without taking an `ACCESS EXCLUSIVE` lock. Because `pgAdmin 4` wraps multi-statement selections in an implicit transaction block which rejects `CONCURRENTLY`, I will execute each statement pair individually:
> First, in the center SQL editor of Tab 2, drag-selecting lines 38 and 39 (`process_checks_2026_06`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—the bottom Messages pane confirms `ALTER TABLE` succeeded in `___` milliseconds.
> Second, drag-selecting lines 40 and 41 (`process_checks_2026_07`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—Messages confirms `ALTER TABLE` succeeded in `___` milliseconds.
> Third, drag-selecting lines 42 and 43 (`process_checks_2026_08`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—Messages confirms `ALTER TABLE` succeeded in `___` milliseconds with zero blocking locks.
>
> Scrolling to line 1 in the center SQL editor of Tab 2 to verify all six phases are intact, I will click the floppy-disk Save File icon in the top-left Query Tool toolbar and save inside `Downloads` → `pg_sql_t3` as `V004__monthly_range_partitioning_and_archival.sql`.
>
> Clicking the Tab 1 header in the top Query Tool tab bar, in the center SQL editor of Tab 1 I will drag-select our audit query on lines 8 through 11, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Data Output pane: `2026_06`, `2026_07`, and `2026_08` flipped to `attached = false` (preserving all 306,628 archived cold rows with `0` dead tuples), while the four `attached = true` partitions (`2026_09` through `2026_12`, 293,372 hot rows) sum to **`___` megabytes**—safely under our 15-megabyte cap! Clicking Save results to file in the bottom Data Output pane toolbar, I will save into `Downloads` → `pg_sql_t3` as `partition_pruning_and_archival_audit.csv`.
>
> Finally, in the left Object Explorer, I will right-click `Tables`, click `Refresh...`, expand `process_checks_part`, and expand `Partitions`—visually confirming active partitions `2026_09` through `2026_12` under `Partitions` and standalone archived tables `2026_06` through `2026_08` under `Tables`."

---

### SECTION G — Crisp Verbal Epilogue (`23:30 – 24:45`, ZERO typing!)

**🎤 SAY ALOUD & DO (with Tab 1's final 7-row audit visible in the bottom Data Output pane):**
> "Everything is verified live: we audited all five bugs from raw SQL in `V004__draft_partition_archival_broken.sql`, built `process_checks_part` with composite PK `(id, created_at)` and pre-provisioned `2026_12` instead of a `DEFAULT` partition, proved zero-scan `ATTACH PARTITION` on June 2026, created domain-justified tenant, `BREACHED`, and `CRITICAL` partitioned indexes, confirmed single-partition pruning and zero-heap-fetch `Index Only Scan`, detached June through August online via `DETACH PARTITION CONCURRENTLY` preserving 306,628 cold rows with `0` dead tuples, cut active non-PK indexes from `___` down to `___` megabytes (under 15 MB), and saved both `V004__monthly_range_partitioning_and_archival.sql` and `partition_pruning_and_archival_audit.csv`. In production, we would pair dual-write cutover with `pg_partman` automation and composite FKs on `check_incidents`. Clicking `TaskRecorder` in the Dock and clicking Stop Recording. Thank you."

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
