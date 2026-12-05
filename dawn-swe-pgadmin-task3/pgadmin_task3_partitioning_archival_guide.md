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

## Part 4: Self-Sufficient Real-Time Recording Script (`19–22 Minutes`)

> [!IMPORTANT]
> **How to Read Part 4 in Real Time (Zero Skipped Clicks, Zero Brain-Split):**
> - **Read ONLY top-to-bottom:** Every single click, toolbar button, tab switch, `Enter` press, line number, drag-select, `Execute`, 2-second pause, `Save File`, `Download CSV`, and `Refresh` is **spoken right inside the `🎤 SAY ALOUD & DO` blocks** — there are ZERO hidden action lists you can accidentally skip!
> - **Rhythm:** Read a `🎤 SAY ALOUD & DO` block while doing the exact click/navigation you are saying → quietly type the short 3–6 line `⌨️ TYPE` SQL block right below it (`6–9 s`) → read the next `🎤 SAY ALOUD & DO` block to highlight, execute, and confirm the output!
> - **Two-Tab Isolation:** Tab 0 = read-only broken draft; Tab 1 = diagnostics, `EXPLAIN`, and final audit CSV; Tab 2 = **ONLY** the 6-phase `V004` migration SQL (click **Save File** at the end — zero drag-selecting!).
> - **Pacing Rule:** Always pause **`~1.5 seconds`** after each click!

---

### SECTION A — Opening Goal Summary & Empty Workspace Setup (`00:00 – 01:45`, max 2:00)

#### Step A1 — Start Recording, Summarize Goal & Open Empty `pgAdmin 4`

*(First: click **Start Recording** in TaskRecorder, pause 1.5 s, click TaskRecorder's yellow Minimize `-` button so only your Chrome Goal Doc is visible.)*

**🎤 SAY ALOUD & DO (summarize naturally while Chrome Goal Doc is visible — then minimize Chrome and open `pgAdmin 4` as you say it!):**
> "Shown in the Chrome window in the center of the screen is the goal for the third stage of our `process_monitor_db` engineering series. Following our read-path index tuning and zero-downtime `sla_tier` migration, `process_checks` holds 600,000 rows spanning June through November 2026 with roughly 24.65 megabytes of non-primary-key indexes.
>
> Today our 90-day retention policy requires archiving June through August 2026 while keeping September through November hot, cutting active non-primary-key index size strictly under 15 megabytes with zero dead tuples, zero data loss, and zero blocking locks. First, I will audit the broken draft migration `V004__draft_partition_archival_broken.sql` and baseline monthly row counts and `check_incidents` foreign-key dependencies. Then I will build a declarative monthly range-partitioned table `process_checks_part` with a composite primary key, pre-provision December 2026 instead of creating a `DEFAULT` partition, demonstrate a zero-scan `ATTACH PARTITION` on June 2026, verify single-partition pruning via `EXPLAIN (ANALYZE, BUFFERS)`, archive June through August using `DETACH PARTITION CONCURRENTLY`, and export both `V004__monthly_range_partitioning_and_archival.sql` and `partition_pruning_and_archival_audit.csv`.
>
> Now I will click the yellow minimize button at the top-left of the Chrome window, pause a second, and click `pgAdmin 4` in the Dock to open our empty workspace."

#### Step A2 — Expand Object Explorer Tree Slowly (`~1.5 s` Pause Between Each Arrow!)

**🎤 SAY ALOUD & DO (perform each expand click in the left Object Explorer right as you name it!):**
> "Opening `pgAdmin 4` from a completely empty window with zero open tabs. In the left Object Explorer, I will click the arrow next to `Servers` and pause a second. Next, I will expand `Local Process Monitor (PG17)`, then `Databases`, then `process_monitor_db`, then `Schemas`, then `public`, and finally `Tables`. Under `Tables` in the left Object Explorer, we see only `check_incidents`, `process_checks`, and `tenants`, confirming the clean post-Task-2 starting state before creating any partitioned tables."

---

### SECTION B — Audit Broken Draft PR (`input 3.sql`) & Baseline Metrics (`01:45 – 05:30`)

#### Step B1 — Open Tab 0, Load `V004__draft_partition_archival_broken.sql` & Diagnose All 5 Bugs

**🎤 SAY ALOUD & DO (click every element right as you speak it!):**
> "In the left Object Explorer, I will click `process_monitor_db`, pause a second, and then click the Query Tool icon in the top-left Object Explorer toolbar to open our first query tab. Now in the top-left Query Tool toolbar, I will click the Open File folder icon, navigate into `Downloads` and then `pg_sql_t3`, select `V004__draft_partition_archival_broken.sql`, and click Open to load the proposed draft PR into the center SQL editor.
>
> Scrolling slowly through `V004__draft_partition_archival_broken.sql` in the center SQL editor, I spot five production-breaking problems:
> First, Attempt 1 runs a direct `DELETE FROM process_checks` for rows before September 2026. Because `check_incidents` holds a foreign key referencing `process_checks`, a direct delete will fail on dependent incident rows, destroy compliance history, and generate over 300,000 dead tuples of bloat.
> Second, Attempt 2 declares a single-column `PRIMARY KEY` on `id` while partitioning by range on `created_at`. PostgreSQL requires every primary key or unique constraint on a partitioned table to include the partition key, so the parent table needs a composite primary key on `(id, created_at)`.
> Third, Attempt 3 creates a `DEFAULT` partition `process_checks_default`. In PostgreSQL 17, a `DEFAULT` partition forces extra `Merge Append` scan overhead on range queries AND completely blocks `DETACH PARTITION CONCURRENTLY`. Instead of a `DEFAULT` partition, we should pre-provision next month's partition, `process_checks_2026_12`.
> Fourth, Attempt 4 runs a bare `ATTACH PARTITION` on `process_checks_2026_06` without a pre-built primary key or a pre-validated `CHECK` constraint, forcing a slow full-table scan and index build under parent lock.
> Fifth, Attempt 5 runs bare `DETACH PARTITION` without `CONCURRENTLY`, acquiring a blocking `ACCESS EXCLUSIVE` lock on the entire parent table."

#### Step B2 — Open Tab 1 (`Diagnostics & Audit`) & Run Baseline Check 1 (Lines 1–4)

**🎤 SAY ALOUD & DO (open Tab 1, click Line 1, explain WHY before typing!):**
> "Leaving `V004__draft_partition_archival_broken.sql` intact in the first tab as a read-only reference, I will click `process_monitor_db` in the left Object Explorer, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open a fresh diagnostics tab, Tab 1. Clicking line 1 in the center SQL editor of Tab 1, I will query the UTC monthly row distribution of `process_checks` across lines 1 through 4 so we know exact row counts across our archival and hot windows."

**⌨️ TYPE in Tab 1 (Lines 1–4 — ~7 s):**
```sql
SELECT to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM') AS month_utc,
       count(*) AS row_count
FROM process_checks
GROUP BY 1 ORDER BY 1;
```

**🎤 SAY ALOUD & DO (execute and read exact values from Data Output!):**
> "Now I will click the triangle Execute button in the top-left Query Tool toolbar and pause a second. In the bottom Data Output pane, `process_checks` spans six months from `2026-06` through `2026-11`, with `___` rows in June, `___` in July, `___` in August, `___` in September, `___` in October, and `___` in November—600,000 rows total."

#### Step B3 — Baseline Check 2: Archival Rows & `check_incidents` FK Dependents (Lines 6–11)

**🎤 SAY ALOUD & DO (click end of line 4, hit Enter twice to line 6, explain WHY before typing!):**
> "Clicking the end of line 4 in the center SQL editor of Tab 1, I will hit Enter twice to move down to line 6. On lines 6 through 11, I will count how many `process_checks` rows fall older than September 1, 2026, alongside a subquery counting how many `check_incidents` rows reference `process_checks` inside the archival window—proving why Attempt 1's direct `DELETE` fails immediately."

**⌨️ TYPE in Tab 1 (Lines 6–11 — ~8 s):**
```sql
SELECT count(*) AS archived_rows,
  (SELECT count(*) FROM check_incidents ci
   JOIN process_checks pc ON pc.id = ci.check_id
   WHERE pc.created_at < '2026-09-01 00:00:00+00') AS fk_incidents
FROM process_checks
WHERE created_at < '2026-09-01 00:00:00+00';
```

**🎤 SAY ALOUD & DO (highlight lines 6–11, click Execute, read exact values!):**
> "Now in the center SQL editor of Tab 1, I will drag-select only lines 6 through 11, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Data Output pane, `archived_rows` is `___` (over half the table) and `fk_incidents` is `___`, confirming why Attempt 1's direct `DELETE` would fail immediately on `check_incidents_check_id_fkey` and otherwise leave over 306,000 dead tuples."

---

### SECTION C — Open Dedicated Tab 2 (`V004 Migration`) & Execute Phases 1–3 (`05:30 – 11:30`)

> [!CAUTION]
> **Tab 2 holds ONLY the 6-phase `V004` migration SQL!** Zero diagnostic queries go into Tab 2, so clicking **Save File** at the end saves all 6 phases cleanly!

#### Step C1 — Open Tab 2 & Type Phase 1: Partitioned Parent Table (Lines 1–13)

**🎤 SAY ALOUD & DO (open Tab 2, click line 1, explain Chunk 1A before typing!):**
> "Now I will click `process_monitor_db` in the left Object Explorer, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open a dedicated migration tab, Tab 2, strictly for `V004__monthly_range_partitioning_and_archival.sql`. Keeping Tab 2 separate from our diagnostic queries guarantees saving Tab 2 later exports every migration phase cleanly. Clicking line 1 in the center SQL editor of Tab 2, I will start Phase 1 on lines 1 through 6 by adding a phase header and defining the first four columns of `process_checks_part` matching `process_checks`."

**⌨️ TYPE in Tab 2 (Lines 1–6 — Chunk 1A, ~8 s):**
```sql
-- Phase 1: Range-partitioned parent (composite PK, no DEFAULT)
CREATE TABLE process_checks_part (
  id BIGINT NOT NULL,
  tenant_id INT NOT NULL REFERENCES tenants(tenant_id),
  process_name VARCHAR(80) NOT NULL,
  status VARCHAR(16) NOT NULL,
```

**🎤 SAY ALOUD & DO (hit Enter to line 7, explain Chunk 1B before typing!):**
> "Hitting Enter to move to line 7 in the center SQL editor of Tab 2, I will finish the remaining columns (`duration_ms`, `payload_meta`, `created_at`, `sla_tier`), add the composite primary key on `(id, created_at)`, preserve the `sla_tier` check constraint from Task 2, and declare `PARTITION BY RANGE (created_at)` through line 13."

**⌨️ TYPE in Tab 2 (Lines 7–13 — Chunk 1B, ~8 s):**
```sql
  duration_ms INT NOT NULL,
  payload_meta JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL,
  sla_tier VARCHAR(16) NOT NULL DEFAULT 'WITHIN_SLA',
  CONSTRAINT pk_pcp PRIMARY KEY (id, created_at),
  CONSTRAINT chk_pcp_sla CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA'))
) PARTITION BY RANGE (created_at);
```

**🎤 SAY ALOUD & DO (highlight lines 1–13, Execute, confirm bottom Messages pane!):**
> "Now in the center SQL editor of Tab 2, I will drag-select lines 1 through 13, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE TABLE` succeeded in `___` milliseconds—`process_checks_part` is now ready with its composite primary key including `created_at`."

#### Step C2 — Phase 2: Timezone-Safe UTC Monthly Partitions `2026_07`..`2026_12` (Lines 15–25)

**🎤 SAY ALOUD & DO (click end of line 13, hit Enter twice to line 15, explain Chunk 2A!):**
> "Clicking the end of line 13 in the center SQL editor of Tab 2, I will hit Enter twice to move down to line 15 for Phase 2. Instead of creating a `DEFAULT` partition which blocks `DETACH PARTITION CONCURRENTLY` and adds `Merge Append` overhead, I will open a timezone-safe `DO` block across lines 15 through 19 to iterate month by month from July through December 2026, pre-provisioning `process_checks_2026_12` while leaving June 2026 standalone for zero-scan `ATTACH PARTITION`."

**⌨️ TYPE in Tab 2 (Lines 15–19 — Chunk 2A, ~8 s):**
```sql
-- Phase 2: Generate Jul..Dec 2026 partitions in UTC (pre-provision Dec, no DEFAULT)
DO $$
DECLARE m DATE;
BEGIN
  FOR m IN SELECT generate_series('2026-07-01'::date,'2026-12-01'::date,'1 month')::date LOOP
```

**🎤 SAY ALOUD & DO (hit Enter to line 20, explain Chunk 2B!):**
> "Hitting Enter to move to line 20 in the center SQL editor of Tab 2, I will write the `EXECUTE format` statement using `AT TIME ZONE 'UTC'` so every partition boundary aligns cleanly to UTC midnight regardless of client session timezone, then close the loop and `DO` block through line 25."

**⌨️ TYPE in Tab 2 (Lines 20–25 — Chunk 2B, ~8 s):**
```sql
    EXECUTE format(
      'CREATE TABLE process_checks_%s PARTITION OF process_checks_part FOR VALUES FROM (%L) TO (%L)',
      to_char(m,'YYYY_MM'), m::timestamp AT TIME ZONE 'UTC',
      (m + interval '1 month')::timestamp AT TIME ZONE 'UTC');
  END LOOP;
END $$;
```

**🎤 SAY ALOUD & DO (highlight lines 15–25, Execute, confirm bottom Messages pane!):**
> "In the center SQL editor of Tab 2, I will drag-select only lines 15 through 25, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, the `DO` block succeeded in `___` milliseconds, creating six monthly partitions from `process_checks_2026_07` through the pre-provisioned `process_checks_2026_12`."

#### Step C3 — Phase 3: Load July–November 2026 Rows (Lines 27–30)

**🎤 SAY ALOUD & DO (click end of line 25, hit Enter twice to line 27, explain Phase 3!):**
> "Clicking the end of line 25 in the center SQL editor of Tab 2, I will hit Enter twice to move down to line 27 for Phase 3. On lines 27 through 30, I will insert all July through November 2026 rows from `process_checks` into `process_checks_part`, letting PostgreSQL route each row automatically to its monthly child partition."

**⌨️ TYPE in Tab 2 (Lines 27–30 — Phase 3, ~6 s):**
```sql
-- Phase 3: Load Jul..Nov 2026 rows into partitioned parent
INSERT INTO process_checks_part
SELECT * FROM process_checks
WHERE created_at >= '2026-07-01 00:00:00+00';
```

**🎤 SAY ALOUD & DO (highlight lines 27–30, Execute, confirm bottom Messages pane!):**
> "In the center SQL editor of Tab 2, I will drag-select only lines 27 through 30, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, `INSERT 0 ___` completed in `___` seconds, routing all 500,022 July through November rows across the five active monthly partitions."

---

### SECTION D — Phase 4: Zero-Scan `ATTACH PARTITION` on June 2026 (Lines 32–45, `11:30 – 14:30`)

#### Step D1 — Stage Standalone June Table & Load June Rows (Lines 32–37)

**🎤 SAY ALOUD & DO (click end of line 30, hit Enter twice to line 32, explain Chunk 4A!):**
> "Clicking the end of line 30 in the center SQL editor of Tab 2, I will hit Enter twice to move down to line 32 for Phase 4, demonstrating zero-scan `ATTACH PARTITION` for June 2026. On lines 32 through 37, I will create the standalone table `process_checks_2026_06` using `LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS` and load all June 2026 rows into it."

**⌨️ TYPE in Tab 2 (Lines 32–37 — Chunk 4A, ~8 s):**
```sql
-- Phase 4: Zero-scan ATTACH PARTITION for Jun 2026
CREATE TABLE process_checks_2026_06
  (LIKE process_checks_part INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
INSERT INTO process_checks_2026_06
SELECT * FROM process_checks
WHERE created_at >= '2026-06-01 00:00:00+00' AND created_at < '2026-07-01 00:00:00+00';
```

**🎤 SAY ALOUD & DO (highlight lines 32–37, Execute, confirm bottom Messages pane!):**
> "In the center SQL editor of Tab 2, I will drag-select lines 32 through 37, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE TABLE` and `INSERT 0 ___` succeeded, staging all 99,978 June 2026 rows in the standalone table."

#### Step D2 — Pre-Build PK & Pre-Validate Range `CHECK` Constraint (Lines 38–41)

**🎤 SAY ALOUD & DO (click end of line 37, hit Enter to line 38, explain Chunk 4B!):**
> "Clicking the end of line 37 in the center SQL editor of Tab 2, I will hit Enter to move to line 38. Before attaching `process_checks_2026_06` to the parent, on lines 38 through 41 I will pre-build its composite primary key `pk_pc_2026_06`, add the matching June date-range `CHECK` constraint `chk_pc_2026_06_rng` as `NOT VALID`, and validate the constraint online so PostgreSQL skips scanning 99,978 rows under parent lock."

**⌨️ TYPE in Tab 2 (Lines 38–41 — Chunk 4B, ~9 s):**
```sql
ALTER TABLE process_checks_2026_06 ADD CONSTRAINT pk_pc_2026_06 PRIMARY KEY (id, created_at);
ALTER TABLE process_checks_2026_06 ADD CONSTRAINT chk_pc_2026_06_rng
  CHECK (created_at >= '2026-06-01 00:00:00+00' AND created_at < '2026-07-01 00:00:00+00') NOT VALID;
ALTER TABLE process_checks_2026_06 VALIDATE CONSTRAINT chk_pc_2026_06_rng;
```

**🎤 SAY ALOUD & DO (highlight lines 38–41, Execute, confirm bottom Messages pane!):**
> "In the center SQL editor of Tab 2, I will drag-select lines 38 through 41, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, the primary key and validated range constraint completed cleanly."

#### Step D3 — Execute Zero-Scan `ATTACH PARTITION` & Drop Redundant `CHECK` (Lines 42–45)

**🎤 SAY ALOUD & DO (click end of line 41, hit Enter to line 42, explain Chunk 4C!):**
> "Clicking the end of line 41 in the center SQL editor of Tab 2, I will hit Enter to move to line 42. On lines 42 through 45, I will set `lock_timeout = '2s'`, attach `process_checks_2026_06` to `process_checks_part` with zero table scan, and drop the now-redundant `chk_pc_2026_06_rng` constraint."

**⌨️ TYPE in Tab 2 (Lines 42–45 — Chunk 4C, ~8 s):**
```sql
SET lock_timeout = '2s';
ALTER TABLE process_checks_part ATTACH PARTITION process_checks_2026_06
  FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');
ALTER TABLE process_checks_2026_06 DROP CONSTRAINT chk_pc_2026_06_rng;
```

**🎤 SAY ALOUD & DO (highlight lines 42–45, Execute, confirm bottom Messages pane!):**
> "In the center SQL editor of Tab 2, I will drag-select lines 42 through 45, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, `ATTACH PARTITION` and dropping the redundant check constraint completed in `___` milliseconds—proving PostgreSQL reused the pre-built primary key and validated `CHECK` constraint to skip a full 100,000-row scan under lock."

---

### SECTION E — Phase 5: Partitioned Indexes & Live Partition Pruning Proof (`14:30 – 17:45`)

#### Step E1 — Recreate Task 1 & Task 2 Non-PK Indexes + `VACUUM ANALYZE` in Tab 2 (Lines 47–53)

**🎤 SAY ALOUD & DO (click end of line 45, hit Enter twice to line 47, explain Chunk 5A!):**
> "Clicking the end of line 45 in the center SQL editor of Tab 2, I will hit Enter twice to move down to line 47 for Phase 5. On lines 47 through 50, I will recreate Task 1's composite tenant index and `CRITICAL` partial covering index directly on `process_checks_part`—PostgreSQL automatically propagates partitioned indexes to every child partition."

**⌨️ TYPE in Tab 2 (Lines 47–50 — Chunk 5A, ~8 s):**
```sql
-- Phase 5: Recreate Task 1 & Task 2 non-PK indexes + VACUUM ANALYZE
CREATE INDEX idx_pcp_tenant_created_id ON process_checks_part (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_pcp_critical_partial ON process_checks_part (created_at DESC, id DESC)
  INCLUDE (tenant_id, process_name, duration_ms) WHERE status = 'CRITICAL';
```

**🎤 SAY ALOUD & DO (hit Enter to line 51, explain Chunk 5B!):**
> "Hitting Enter to move to line 51 in the center SQL editor of Tab 2, I will add Task 2's partial `BREACHED` SLA covering index on lines 51 and 52, followed by `VACUUM ANALYZE process_checks_part` on line 53 to populate planner statistics and visibility maps for `Index Only Scan`."

**⌨️ TYPE in Tab 2 (Lines 51–53 — Chunk 5B, ~7 s):**
```sql
CREATE INDEX idx_pcp_sla_breached_partial ON process_checks_part (created_at DESC, id DESC)
  INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier = 'BREACHED';
VACUUM ANALYZE process_checks_part;
```

**🎤 SAY ALOUD & DO (highlight lines 47–53, Execute, confirm Messages, then switch to Tab 1!):**
> "In the center SQL editor of Tab 2, I will drag-select lines 47 through 53, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Messages pane, all three partitioned indexes and `VACUUM ANALYZE` completed in `___` seconds. Now I will click the Tab 1 header in the top query tab bar and pause a second to prove single-partition pruning via `EXPLAIN (ANALYZE, BUFFERS)`."

#### Step E2 — Verification 1: Single-Partition Pruning on Task 1 Tenant Feed Query in Tab 1 (Lines 13–18)

**🎤 SAY ALOUD & DO (click end of line 11 in Tab 1, hit Enter twice to line 13, explain WHY!):**
> "Clicking the end of line 11 in the center SQL editor of Tab 1, I will hit Enter twice to move down to line 13. On lines 13 through 18, I will write `EXPLAIN (ANALYZE, BUFFERS)` for Task 1's tenant activity feed query scoped to November 2026 to verify PostgreSQL prunes six of the seven monthly partitions at planning time with zero `Merge Append`."

**⌨️ TYPE in Tab 1 (Lines 13–18 — ~8 s):**
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks_part
WHERE tenant_id = 42 AND created_at >= '2026-11-01 00:00:00+00'
  AND created_at < '2026-12-01 00:00:00+00'
ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO (highlight lines 13–18, Execute twice with 2 s wait, read Data Output!):**
> "In the center SQL editor of Tab 1, I will drag-select lines 13 through 18, pause a second, click the Execute button in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, the plan performs a direct `Index Scan` solely on `process_checks_2026_11`—zero `Merge Append`, six of seven partitions pruned, buffers `___`, execution time `___` milliseconds."

#### Step E3 — Verification 2: Pruning + `Index Only Scan` on Task 2 `BREACHED` SLA Query in Tab 1 (Lines 20–25)

**🎤 SAY ALOUD & DO (click end of line 18 in Tab 1, hit Enter twice to line 20, explain WHY!):**
> "Clicking the end of line 18 in the center SQL editor of Tab 1, I will hit Enter twice to move down to line 20. On lines 20 through 25, I will write `EXPLAIN (ANALYZE, BUFFERS)` for Task 2's `BREACHED` SLA dashboard query scoped to November 2026 to confirm both partition pruning and a zero-heap-fetch `Index Only Scan`."

**⌨️ TYPE in Tab 1 (Lines 20–25 — ~8 s):**
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT created_at, id, tenant_id, process_name, duration_ms
FROM process_checks_part
WHERE sla_tier = 'BREACHED' AND created_at >= '2026-11-01 00:00:00+00'
  AND created_at < '2026-12-01 00:00:00+00'
ORDER BY created_at DESC, id DESC LIMIT 50;
```

**🎤 SAY ALOUD & DO (highlight lines 20–25, Execute twice with 2 s wait, read Data Output!):**
> "In the center SQL editor of Tab 1, I will drag-select lines 20 through 25, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, the query uses an `Index Only Scan` strictly on `process_checks_2026_11` with `Heap Fetches: ___`, buffers `___`, and execution time `___` milliseconds—confirming full partition pruning with zero `DEFAULT` partition overhead."

#### Step E4 — Verification 3: Pre-Archival Index Footprint Snapshot in Tab 1 (Lines 27–31)

**🎤 SAY ALOUD & DO (click end of line 25 in Tab 1, hit Enter twice to line 27, explain WHY!):**
> "Clicking the end of line 25 in the center SQL editor of Tab 1, I will hit Enter twice to move down to line 27. Before archiving the three cold partitions older than 90 days, on lines 27 through 31 I will query `pg_inherits`, `pg_class`, and `pg_index` to record our pre-archival active partition count and active non-primary-key index size in megabytes—expecting 7 partitions and roughly 25 megabytes, above our 15-megabyte hot-window budget."

**⌨️ TYPE in Tab 1 (Lines 27–31 — ~8 s):**
```sql
SELECT count(*) AS active_parts,
  round(sum(pg_indexes_size(c.oid) - pg_relation_size(i.indexrelid)) / 1048576.0, 2) AS non_pk_mb
FROM pg_inherits inh JOIN pg_class c ON c.oid = inh.inhrelid
JOIN pg_index i ON i.indrelid = c.oid AND i.indisprimary
WHERE inh.inhparent = 'process_checks_part'::regclass;
```

**🎤 SAY ALOUD & DO (highlight lines 27–31, Execute, read Data Output, then switch to Tab 2!):**
> "In the center SQL editor of Tab 1, I will drag-select lines 27 through 31, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Data Output pane, before archival we have `___` active partitions and `___` megabytes of active non-primary-key indexes—matching our ~24.65 megabyte post-Task-2 baseline and currently above our 15-megabyte hot-window budget. Now I will click the Tab 2 header in the top query tab bar and pause a second to add Phase 6."

---

### SECTION F — Phase 6: Non-Blocking `DETACH PARTITION CONCURRENTLY`, Exports & Tree Confirmation (`17:45 – 20:30`)

#### Step F1 — Type Phase 6 in Tab 2 & Run Each `DETACH CONCURRENTLY` Line Individually (Lines 55–58)

**🎤 SAY ALOUD & DO (click end of line 53 in Tab 2, hit Enter twice to line 55, explain WHY!):**
> "Clicking the end of line 53 in the center SQL editor of Tab 2, I will hit Enter twice to move down to line 55 for Phase 6. On lines 55 through 58, I will write three `ALTER TABLE process_checks_part DETACH PARTITION ... CONCURRENTLY` statements to archive June, July, and August 2026 online. Because we omitted the `DEFAULT` partition, PostgreSQL allows non-blocking concurrent detaches, and I will highlight and run each line individually so `pgAdmin 4` does not wrap multiple lines into an implicit transaction block."

**⌨️ TYPE in Tab 2 (Lines 55–58 — Phase 6, ~7 s):**
```sql
-- Phase 6: Online non-blocking 90-day retention archival (run each line individually)
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_06 CONCURRENTLY;
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_07 CONCURRENTLY;
ALTER TABLE process_checks_part DETACH PARTITION process_checks_2026_08 CONCURRENTLY;
```

**🎤 SAY ALOUD & DO (run line 56, then line 57, then line 58 ONE BY ONE as you speak!):**
> "First, in the center SQL editor of Tab 2, I will drag-select only line 56 for `process_checks_2026_06`, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `ALTER TABLE` succeeded in `___` milliseconds.
> Second, in the center SQL editor of Tab 2, I will drag-select only line 57 for `process_checks_2026_07`, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `ALTER TABLE` succeeded in `___` milliseconds.
> Third, in the center SQL editor of Tab 2, I will drag-select only line 58 for `process_checks_2026_08`, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `ALTER TABLE` succeeded in `___` milliseconds—all three cold months are now detached online with zero blocking locks."

#### Step F2 — Visually Verify Lines 1–58 & Save Complete `final output 1.sql` Directly from Tab 2

**🎤 SAY ALOUD & DO (scroll to line 1, click Save File, save in `Downloads/pg_sql_t3`, then switch to Tab 1!):**
> "Scrolling to line 1 in the center SQL editor of Tab 2, I verify all six phases—from Phase 1 `CREATE TABLE process_checks_part` on line 1 through Phase 6 `DETACH PARTITION process_checks_2026_08 CONCURRENTLY` on line 58—are present with zero diagnostic clutter. Now I will click the floppy-disk Save File icon in the top-left Query Tool toolbar, pause a second, navigate into `Downloads` and `pg_sql_t3`, type the filename `V004__monthly_range_partitioning_and_archival.sql`, and click Save. Next, I will click the Tab 1 header in the top query tab bar and pause a second to run our final post-archival audit."

#### Step F3 — Run Final Audit Query in Tab 1 (Lines 33–43) & Export `final output 2.csv`

**🎤 SAY ALOUD & DO (click end of line 31 in Tab 1, hit Enter twice to line 33, explain Chunk 4A!):**
> "Clicking the end of line 31 in the center SQL editor of Tab 1, I will hit Enter twice to move down to line 33 for our final retention audit. On lines 33 through 37, I will select the table name, active attached partition count from `pg_inherits`, hot row count in `process_checks_part`, and total preserved archived rows across the three standalone tables `2026_06`, `2026_07`, and `2026_08`."

**⌨️ TYPE in Tab 1 (Lines 33–37 — Chunk 4A, ~9 s):**
```sql
SELECT 'process_checks_part' AS table_name,
  (SELECT count(*) FROM pg_inherits WHERE inhparent = 'process_checks_part'::regclass) AS active_parts,
  (SELECT count(*) FROM process_checks_part) AS hot_rows,
  (SELECT count(*) FROM process_checks_2026_06) + (SELECT count(*) FROM process_checks_2026_07)
    + (SELECT count(*) FROM process_checks_2026_08) AS archived_rows,
```

**🎤 SAY ALOUD & DO (hit Enter to line 38, explain Chunk 4B!):**
> "Hitting Enter to move to line 38 in the center SQL editor of Tab 1, I will add the remaining two audit columns across lines 38 through 43: active non-primary-key index size in megabytes across attached partitions, and total dead tuples across all 2026 partitions from `pg_stat_user_tables`—expecting active non-PK indexes well under 15 megabytes and zero dead tuples."

**⌨️ TYPE in Tab 1 (Lines 38–43 — Chunk 4B, ~8 s):**
```sql
  (SELECT round(sum(pg_indexes_size(c.oid) - pg_relation_size(i.indexrelid)) / 1048576.0, 2)
   FROM pg_inherits inh JOIN pg_class c ON c.oid = inh.inhrelid
   JOIN pg_index i ON i.indrelid = c.oid AND i.indisprimary
   WHERE inh.inhparent = 'process_checks_part'::regclass) AS active_non_pk_mb,
  (SELECT coalesce(sum(n_dead_tup), 0)
   FROM pg_stat_user_tables WHERE relname LIKE 'process_checks_2026_%') AS dead_tups;
```

**🎤 SAY ALOUD & DO (highlight lines 33–43, Execute, read EVERY exact column, then export CSV!):**
> "In the center SQL editor of Tab 1, I will drag-select lines 33 through 43, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Data Output pane, the audit confirms: `table_name` is `process_checks_part`, `active_parts` is `___` (September through December 2026), `hot_rows` is `___`, `archived_rows` is `___` (preserving all 600,000 rows with zero data loss), `active_non_pk_mb` dropped from `___` megabytes down to `___` megabytes—roughly a 51 percent reduction well under our 15-megabyte target—and `dead_tups` is `___`.
>
> Now in the bottom Data Output pane toolbar, I will click the Save results to file download icon, pause a second, navigate into `Downloads` and `pg_sql_t3`, name the file `partition_pruning_and_archival_audit.csv`, and click Save."

#### Step F4 — Refresh & Expand Object Explorer to Visually Confirm Active & Archived Tables

**🎤 SAY ALOUD & DO (perform each click in the left Object Explorer right as you speak it!):**
> "Finally, in the left Object Explorer, I will right-click `Tables`, pause a second, and click `Refresh...` to load the new partition objects. Next, I will click the expand arrow next to `process_checks_part` in the left Object Explorer, pause a second, and expand `Partitions`. Under `Partitions`, we visually confirm the four active partitions—`process_checks_2026_09`, `process_checks_2026_10`, `process_checks_2026_11`, and the pre-provisioned `process_checks_2026_12`—while `process_checks_2026_06`, `process_checks_2026_07`, and `process_checks_2026_08` now appear cleanly as standalone archived tables under `Tables` ready for cold storage export."

---

### SECTION G — Concise Verbal Epilogue (`20:30 – 22:00`, ≤ 4:00, ZERO typing!)

**🎤 SAY ALOUD & DO (keep Tab 1's final audit row visible in Data Output while speaking, then click TaskRecorder → Stop Recording!):**
> "All acceptance criteria are verified live: we audited and rejected all five bugs in `V004__draft_partition_archival_broken.sql`, built a declarative monthly range-partitioned architecture (`process_checks_part`) preserving Task 1 and Task 2's constraints and indexes, demonstrated a zero-scan `ATTACH PARTITION` on June 2026, proved planning-time single-partition pruning and zero-heap-fetch `Index Only Scan` on November queries with zero `Merge Append`, archived `___` rows via `DETACH PARTITION CONCURRENTLY` with `___` dead tuples, slashed active non-primary-key index size from `___` megabytes down to `___` megabytes—strictly under our 15-megabyte hot-window cap—and saved both `V004__monthly_range_partitioning_and_archival.sql` and `partition_pruning_and_archival_audit.csv` in `Downloads/pg_sql_t3`.
>
> The four key engineering decisions were: replacing `DELETE` with declarative range partitioning and `DETACH PARTITION CONCURRENTLY` to avoid breaking `check_incidents` foreign keys and creating over 306,000 dead tuples; adopting a composite primary key `(id, created_at)` required by PostgreSQL for local partition uniqueness; omitting the `DEFAULT` partition and pre-provisioning `process_checks_2026_12` in UTC so PostgreSQL eliminates `Merge Append` overhead and allows concurrent detaches; and pre-building the primary key plus pre-validating a range `CHECK` constraint on June 2026 so `ATTACH PARTITION` finishes in milliseconds without scanning 100,000 rows under parent lock.
>
> One production caveat: before swapping live application traffic from `process_checks` to `process_checks_part`, we would pair dual-write triggers or logical replication with an automated `pg_partman` or cron job provisioning future monthly partitions ahead of schedule and updating `check_incidents` to reference `(check_id, check_created_at)`. The classic mistake novices make is adding a `DEFAULT` partition as a safety net without realizing it silently blocks `DETACH PARTITION CONCURRENTLY` in production, or deleting old rows in place and triggering massive MVCC bloat. Now I will click `TaskRecorder` in the Dock and click Stop Recording. Thank you."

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
