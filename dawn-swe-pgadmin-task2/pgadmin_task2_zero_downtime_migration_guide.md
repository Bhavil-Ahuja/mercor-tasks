# Project Dawn — SWE Task 2 Master Guide (Chain Continuation): Zero-Downtime PostgreSQL Schema Migration, Lock Profiling, Batched Backfill & Online Index-Bloat Recovery (`pgAdmin`)

> [!IMPORTANT]
> **Domain (locked in Studio):** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
> **Main app:** `pgAdmin` (solo app — 100% of screen time in priority app).
> **Chain position:** **`Continues a chain`** → Parent task: **Task 1 (`5sq4249e`)** *(paste your Task 1 Studio URL in the `Parent task link` field!)*.
> **Target recording length:** `17–20 min` (hard floor `15:00`, ceiling `50:59`; intro ≤ `2:00`, epilogue ≤ `4:00`).
> **Typing limit:** `35%` (Coding task) — script stays around **~22–25%** via Copy/Edit from `V003__draft_sla_migration_broken.sql` and reusable 1-line catalog queries.
> **Task Variety (MANDATORY!):** Change at least ONE macOS desktop setting from Task 1 (e.g., move **Dock to the Right** OR switch to **Light Mode** + different built-in wallpaper + different Accent Color) and record it in Studio's Display card!

All files for Task 2 live in this folder:

```text
dawn-swe-pgadmin-task2/
├── pgadmin_task2_zero_downtime_migration_guide.md      <-- this guide
├── docker-compose.yml                                  <-- boots Postgres 17 in exact post-Task-1 state
├── init/
│   └── 002_apply_task1_state.sql                       <-- auto-applies Task 1's 3 indexes & drops legacy ones
└── inputs/
    ├── V002__process_checks_index_and_keyset.sql       <-- Task 1 final output 1 ("input 1.sql" — Earlier work)
    ├── index_footprint_and_stats_audit.csv             <-- Task 1 final output 2 ("input 2.csv" — Earlier work)
    └── V003__draft_sla_migration_broken.sql            <-- broken junior PR draft ("input 3.sql" — Gemini head start)
```

---

## Part 0: Why This Goes Deeper Than Task 1 (Zero Repeats!)

| Aspect | Task 1 (`5sq4249e` — Read Path) | Task 2 (This Task — Write Path & Online DDL) |
|---|---|---|
| **Core engineering problem** | Slow `SELECT` queries (`OFFSET 25000`, skewed status, `DATE_TRUNC` join) | Unsafe schema migration (`V003` draft) adding `NOT NULL` `sla_tier` + `CHECK` + backfill on 600k rows with live FK under a **2-second lock limit** |
| **Brand-new PostgreSQL features & catalogs** | `EXPLAIN (ANALYZE, BUFFERS)`, keyset pagination, `DROP INDEX CONCURRENTLY` | **`pg_locks`** live lock-mode inspection, **`SET lock_timeout = '2s'`**, PG11+ **fast metadata `DEFAULT`**, **`CREATE PROCEDURE`** with per-batch **`COMMIT`**, two-phase **`NOT VALID` → `VALIDATE CONSTRAINT`** (`ShareUpdateExclusiveLock`), PG12+ **zero-scan `SET NOT NULL`**, **`pg_stat_user_tables`** MVCC dead-tuple audit, **`REINDEX INDEX CONCURRENTLY`** to recover B-tree bloat |
| **Genuine continuation link** | Left `process_checks` at `23.6 MB` non-PK indexes (`< 30 MB` cap) | Task 2's 176,000 non-HOT backfill updates **bloat Task 1's `idx_pc_tenant_created_id` from `23 MB` → `41 MB` (`42.95 MB > 30 MB`)** even after `VACUUM ANALYZE`! You diagnose that B-tree bloat and recover online via **`REINDEX INDEX CONCURRENTLY`**, bringing total back to **`24.65 MB < 30 MB`** and proving zero regression on Task 1's `V002` keyset query! |

---

## Part 1: Studio Idea Submission (`Continues a chain` — Paraphrase Everything!)

> [!WARNING]
> **Studio rule:** Write every field **in your own words** — never copy-paste from any AI.

### Card: `Describe idea`
- **`Domain*`:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
- **`Goal*` (1–2 sentences)** *(reuse verbatim in Goal doc, TaskRecorder Task Description, and `Metadata.rtf` → Request)*:
  > *Re-engineer and dry-run an unsafe schema migration in pgAdmin on our Task 1-optimized 600,000-row PostgreSQL `process_checks` table to add a `NOT NULL` `sla_tier` column, `CHECK` constraints, and an SLA-breach index under a strict 2-second `lock_timeout` without breaking Task 1's 30 MB secondary-index budget or sub-15 ms keyset latency. The result is a verified, zero-downtime Expand-Contract SQL migration script plus a live PostgreSQL post-migration bloat and index-footprint audit CSV ready for production deployment.*

### Card: `Describe Apps`
- **`Main app*`:** `pgAdmin`
- **`Supporting apps`:** *(leave blank — solo `pgAdmin`)*

### Card: `Select Chain`
- **`Chain*`:** **`Continues a chain`**
- **`Parent task link*`:** *(paste the exact Studio URL of your approved Task 1 `5sq4249e`!)*
- **`How this continues the parent task*`** — paraphrase:
  > *This task starts directly from Task 1's optimized `process_monitor_db` state (`V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv`, which brought `process_checks` + `check_incidents` non-PK indexes down to 23.6 MB under a 30 MB cap and keyset pagination under 1 ms). While Task 1 tuned read-path queries, Task 2 tackles a far deeper write-path production challenge on the same live schema: safely adding and backfilling a `NOT NULL` `sla_tier` column from a broken draft PR (`V003__draft_sla_migration_broken.sql`) under a 2-second lock limit, empirically measuring lock modes in `pg_locks`, mitigating MVCC and B-tree index bloat that the backfill introduces into Task 1's `idx_pc_tenant_created_id`, and confirming Task 1's 30 MB budget and keyset performance stay intact.*

### Card: `Describe Expertise and workflow`

- **`Expertise 1 of 3: What*`** — paraphrase:
  > *(1) Auditing a naive blocking PostgreSQL migration PR and weighing in-place batched Expand-Contract vs. shadow-table swap against a live foreign key (`check_incidents → process_checks`); (2) using PostgreSQL 11+ fast metadata `DEFAULT 'WITHIN_SLA'` combined with a `PL/pgSQL` `PROCEDURE` that commits 25,000-ID batches (`COMMIT` per chunk) updating only the 176,000 non-default rows (29.3%) to slash MVCC dead tuples by 70.7%; (3) proving live lock modes via `pg_locks` inside a transaction to confirm two-phase `ADD CONSTRAINT ... NOT VALID` → `VALIDATE CONSTRAINT` acquires only `ShareUpdateExclusiveLock`, followed by PostgreSQL 12+ zero-scan `SET NOT NULL` promotion under `SET lock_timeout = '2s'`; (4) auditing post-backfill MVCC dead tuples (`pg_stat_user_tables`) and non-HOT B-tree index bloat (`idx_pc_tenant_created_id` swelling from 23 MB to 41 MB even after `VACUUM ANALYZE`), rejecting blocking `VACUUM FULL` / bare `REINDEX`, and recovering online via `VACUUM ANALYZE` + `REINDEX INDEX CONCURRENTLY` plus a tiny partial breach index to stay under 30 MB.*

- **`Expertise 2 of 3: Why*`** — paraphrase:
  > *PostgreSQL lock-queue amplification (`ACCESS EXCLUSIVE` piling up incoming reads behind an open query), MVCC write amplification from non-HOT updates on `fillfactor = 100` tables, `PROCEDURE`-level transactional batch commits vs. `DO` blocks, the PG12+ zero-scan `SET NOT NULL` optimization via a validated `NOT NULL` check constraint, and the fact that `VACUUM` reclaims heap tuples without shrinking bloated B-tree indexes are production failure modes that only surface with years of running live high-volume PostgreSQL migrations.*

- **`Expertise 3 of 3: Novice*`** *(how a novice fails AND why you wouldn't)* — paraphrase:
  > *A novice would run the draft PR in one `BEGIN...COMMIT` block: updating all 600,000 rows at once (creating 600,000 dead tuples and doubling table size), running `SET NOT NULL` and `CHECK` without `NOT VALID` (holding `ACCESS EXCLUSIVE` for full-table scans with no `lock_timeout`), creating a full `(sla_tier, created_at DESC, id DESC)` index (~24 MB) that breaks the 30 MB cap, and either failing to check post-backfill index bloat or running blocking `VACUUM FULL` / bare `REINDEX` to fix it. I wouldn't make those mistakes because I evaluate in-place vs. shadow-table trade-offs upfront, leverage fast metadata defaults + committed 25k-ID `PROCEDURE` batches to skip 70.7% of row updates, verify `ShareUpdateExclusiveLock` in `pg_locks` under `lock_timeout = '2s'`, use PG12+ zero-scan `SET NOT NULL`, and resolve post-backfill B-tree bloat online with `REINDEX INDEX CONCURRENTLY`.*

- **`Anticipated judgment calls*`** *(4 numbered calls with trade-offs, experience rationale, and dependencies)* — paraphrase:
  > *1. Batched in-place Expand-Contract vs. Shadow-table backfill: Weigh creating a new `process_checks_new` shadow table with sync triggers and atomic swap vs. an in-place Expand-Contract migration. Because `check_incidents` holds a live FK referencing `process_checks(id)` and swapping requires rebuilding all 3 Task-1 indexes, re-validating the FK, and doubling disk space, in-place batched backfill wins cleanly here (whereas shadow-table would win for an incompatible column-type rewrite on a 500M-row table). Choosing the right migration topology under FK and disk constraints takes years of production DB experience.*
  > *2. Fast metadata `DEFAULT 'WITHIN_SLA'` + `PROCEDURE` batching vs. full 600k-row `UPDATE`: Depends on auditing `sla_tier` distribution first (70.67% = 424,000 rows are `WITHIN_SLA`; only 176,000 rows are `AT_RISK` or `BREACHED`). Weigh a plain nullable `ADD COLUMN` + updating all 600,000 rows vs. PG11+ fast metadata `DEFAULT 'WITHIN_SLA'` + a `PL/pgSQL` `PROCEDURE` committing 25,000-ID batches only for `WHERE status <> 'OK' OR duration_ms >= 250`. Skipping the 424,000 default rows cuts MVCC dead tuples and WAL volume by 70.7%, and `PROCEDURE` commits release row locks between chunks.*
  > *3. Two-phase `NOT VALID` / `VALIDATE CONSTRAINT` + PG12+ zero-scan `SET NOT NULL` under `lock_timeout = '2s'`: Depends on completing the batched backfill first with zero remaining `NULL`s. Weigh direct `SET NOT NULL` + `ADD CONSTRAINT CHECK` (which hold `ACCESS EXCLUSIVE` during full-table scans and risk lock-queue outages) vs. `ADD CONSTRAINT ... NOT VALID` (`< 2 ms` metadata lock) → `VALIDATE CONSTRAINT` (verified in `pg_locks` to take only `ShareUpdateExclusiveLock`) → instant zero-scan `SET NOT NULL` (`< 1 ms`) → dropping the temporary `chk_pc_sla_nn` constraint.*
  > *4. Online B-tree bloat recovery (`REINDEX INDEX CONCURRENTLY`) + partial breach index vs. `VACUUM FULL` / full index: Depends on inspecting `pg_stat_user_tables` and `pg_stat_user_indexes` after the 176,000 non-HOT backfill updates (which bloat Task 1's `idx_pc_tenant_created_id` from 23 MB to ~41 MB, breaching the 30 MB cap even after `VACUUM ANALYZE`). Weigh blocking `VACUUM FULL` or leaving the bloated index vs. non-blocking `VACUUM ANALYZE` + `REINDEX INDEX CONCURRENTLY` (shrinking total non-PK indexes back from ~43 MB to ~24.6 MB `< 30 MB`) paired with a tiny `848 kB` partial covering index `WHERE sla_tier = 'BREACHED'` instead of the PR's full `sla_tier` index.*

- **`Workflow 1 of 4: Phases*`** — paraphrase:
  > *(1) Connect to Task 1's `process_monitor_db` in pgAdmin, load `V003__draft_sla_migration_broken.sql` (`input 3.sql`) and `V002__process_checks_index_and_keyset.sql` (`input 1.sql`), and baseline `pg_stat_user_tables` (0 dead tuples, 92 MB heap), `pg_stat_user_indexes` (23.6 MB non-PK matching `input 2.csv`), and `sla_tier` skew (70.67% `WITHIN_SLA`, 27.08% `AT_RISK`, 2.25% `BREACHED`); (2) diagnose the 4 hazards in the draft PR, reject shadow-table swap, and execute Phase 1 (`SET lock_timeout = '2s'` + PG11+ fast `DEFAULT 'WITHIN_SLA'`) + Phase 2 (`PROCEDURE backfill_sla_tier(25000)` updating only 176,000 rows in committed chunks); (3) inspect post-backfill MVCC dead tuples (`176,000`) and run Phase 3 two-phase `NOT VALID` + `VALIDATE CONSTRAINT` while verifying `ShareUpdateExclusiveLock` live in `pg_locks`, then execute PG12+ zero-scan `SET NOT NULL` promotion and drop the temporary check; (4) create partial covering index `idx_pc_sla_breached_partial` (`CONCURRENTLY`), run `VACUUM ANALYZE`, diagnose that Task 1's `idx_pc_tenant_created_id` bloated from 23 MB to 41 MB (`42.95 MB > 30 MB`), and recover online via `REINDEX INDEX CONCURRENTLY` back down to 24.65 MB; (5) verify `< 1 ms` `Index Only Scan` (`Heap Fetches: 0`) on the SLA breach query and zero regression on Task 1's `V002` keyset query, export `migration_lock_and_bloat_audit.csv`, and save `V003__zero_downtime_sla_tier_migration.sql`.*

- **`Workflow 2 of 4: Rising complexity*`** — paraphrase:
  > *The task progresses from reviewing a broken PR and baselining table/index health, to building a transactional batched `PL/pgSQL` `PROCEDURE` that skips 70.7% of rows via fast defaults, to empirically inspecting `pg_locks` during two-phase constraint validation and zero-scan `SET NOT NULL` promotion, and finally diagnosing and fixing a second-order MVCC/B-tree index bloat regression on Task 1's index via `REINDEX INDEX CONCURRENTLY`.*

- **`Workflow 3 of 4: Constraints and decisions*`** — paraphrase:
  > *Constraints: every `ACCESS EXCLUSIVE` lock `< 2s` (`SET lock_timeout = '2s'`); zero read/write downtime during 600k-row scans (`ShareUpdateExclusiveLock` only); live FK from `check_incidents` to `process_checks(id)`; preserve Task 1's `< 30 MB` non-PK secondary index cap and `< 15 ms` keyset latency; no blocking `VACUUM FULL` or bare `REINDEX`. Decisions: in-place Expand-Contract over shadow-table; fast `DEFAULT` + 25k-row `PROCEDURE` commits over 600k-row `UPDATE`; `NOT VALID` → `VALIDATE` → zero-scan `SET NOT NULL`; partial `BREACHED` index (`848 kB`) over full `sla_tier` index; `VACUUM ANALYZE` + `REINDEX INDEX CONCURRENTLY` to pull bloated indexes from 42.95 MB back to 24.65 MB.*

- **`Workflow 4 of 4: Changes to your files*`** — paraphrase:
  > *The Task-1-optimized database gains a validated, constrained `NOT NULL` `sla_tier` column backfilled across 600,000 rows, a `backfill_sla_tier` stored procedure, an `848 kB` partial SLA-breach index, and concurrently reindexed non-bloated B-trees (`24.65 MB < 30 MB`). The unsafe draft PR (`input 3.sql`) is replaced with a production-ready Expand-Contract SQL migration (`final output 1.sql`), accompanied by a live catalog audit CSV (`final output 2.csv`) verifying final index sizes and active scan counts.*

- **`Your input files*`** (`+ Add Item`):
  - Item `1` · `.sql` · `V002__process_checks_index_and_keyset.sql` — Final output 1 from parent Task 1 (`5sq4249e`), containing the verified concurrent indexes and keyset pagination query used to confirm zero regression.
  - Item `2` · `.csv` · `index_footprint_and_stats_audit.csv` — Final output 2 from parent Task 1 (`5sq4249e`), documenting the `23.6 MB` baseline non-PK secondary index budget we must preserve under `30 MB`.
  - Item `3` · `.sql` · `V003__draft_sla_migration_broken.sql` — Synthetic PII-free unsafe draft PR migration created with Gemini before recording (naive single-transaction `ADD COLUMN`, 600k-row `UPDATE`, blocking `SET NOT NULL`/`CHECK`, full `sla_tier` index, plus our 2s lock & 30 MB constraints).
- **`Your final output files*`** (`+ Add Item`):
  - Item `1` · `.sql` · `V003__zero_downtime_sla_tier_migration.sql` — Verified zero-downtime Expand-Contract PostgreSQL migration (`lock_timeout`, fast default, batched `PROCEDURE`, `NOT VALID`/`VALIDATE`, zero-scan `SET NOT NULL`, partial breach index, `VACUUM ANALYZE`, `REINDEX INDEX CONCURRENTLY`).
  - Item `2` · `.csv` · `migration_lock_and_bloat_audit.csv` — Live PostgreSQL `pg_stat_user_indexes` audit CSV exported from pgAdmin proving all 4 non-PK indexes stay under 30 MB (`24.65 MB`) after concurrent reindexing and are actively scanned.

---

## Part 2: Gemini Prompt (For `input 3.sql` Head-Start Disclosure)

Before recording, paste this into **Gemini** for compliant head-start disclosure of `input 3.sql` (`V003__draft_sla_migration_broken.sql`):

```text
I am a senior backend engineer reviewing a junior developer's PostgreSQL 17 migration PR for a
600,000-row table `process_checks` (with a live FK from `check_incidents` and an existing 23.6 MB
non-PK secondary index footprint under a 30 MB budget). Draft a synthetic, PII-free UNSAFE SQL file
`V003__draft_sla_migration_broken.sql` that commits four classic production mistakes inside a single
BEGIN...COMMIT transaction:
1) Adds `sla_tier VARCHAR(16)` with no default, then runs a single 600,000-row UPDATE setting
   'BREACHED' (status='CRITICAL' OR duration_ms>=1500), 'AT_RISK' (status='WARNING' OR duration_ms>=250),
   else 'WITHIN_SLA'.
2) Runs `ALTER COLUMN sla_tier SET NOT NULL` and `ADD CONSTRAINT chk_pc_sla_tier CHECK (...)` directly
   without NOT VALID or lock_timeout.
3) Runs a blocking `CREATE INDEX idx_pc_sla_tier_full ON process_checks (sla_tier, created_at DESC, id DESC)`.
Include header comments documenting our 4 constraints: <2s ACCESS EXCLUSIVE lock_timeout, zero-downtime
validation, minimal MVCC bloat, and preserving the <30 MB index cap and <15 ms keyset latency.
```

---

## Part 3: Pre-Recording Setup & Desktop Variety Checklist

- [ ] **MANDATORY Task Variety (different from Task 1!):** Change at least ONE desktop setting from Task 1 (e.g., move **Dock from Left to Right**, OR switch to **Light Mode** + different built-in wallpaper + different Accent Color) and log it in Studio's **Display** card!
- [ ] **Menu-bar clock shows seconds**, default cursor, **no full screen** (ordinary window Fill).
- [ ] **Fresh Post-Task-1 Database:** Boot `process-monitor-db` from `dawn-swe-pgadmin-task2/docker-compose.yml` (`app_admin` / `dev_password`) and confirm ONLY Task 1's 3 indexes exist (`23 MB`, `576 kB`, `32 kB`) and `sla_tier` does NOT exist yet!
  ```bash
  cd /path/to/mercor-tasks/dawn-swe-pgadmin-task2
  /Applications/Docker.app/Contents/Resources/bin/docker compose down -v && /Applications/Docker.app/Contents/Resources/bin/docker compose up -d
  ```
- [ ] **Clean neutral folder `~/Downloads/pg_sql_t2/`:** Contains ONLY the 3 input files (`V002__process_checks_index_and_keyset.sql`, `index_footprint_and_stats_audit.csv`, `V003__draft_sla_migration_broken.sql`). Zero Mercor/Dawn files or old outputs!
- [ ] **Neutral Goal Doc title:** Chrome Google Doc titled **`Zero-Downtime PostgreSQL Schema Migration Goal`** showing ONLY your approved `Goal*` text. Only visible window behind TaskRecorder.
- [ ] **`pgAdmin 4` (`app_admin`) — MUST START COMPLETELY EMPTY!** Close **every** old Query Tool tab from previous runs (click `×` on each tab until only the blank Dashboard / empty workspace remains), right-click **`Local Process Monitor (PG17)` → Disconnect from server**, collapse **Servers**, size window to Fill, then **minimize** (`-`).
- [ ] **TaskRecorder 2.5.0:** Exact approved `Goal*` in Task Description, `Used Apps` = **`pgAdmin`**, all 3 permissions green, mic checked.
- [ ] **Accessibility Inspector:** Running (red-button closed, dot under Dock icon). **Slack & unused apps QUIT.** Focus → Do Not Disturb ON.

---

## Part 4: Review #1-Hardened Live-Recording Script (`20–24 Minutes`)

> [!IMPORTANT]
> **6 Review #1 Rules (every blocking item & growth note from Khaled M fixed!):**
> 1. **BLOCKING FIX #1 — Copy ALL 4 Phases into `V003__zero_downtime_sla_tier_migration.sql`:** In Step F2, start your drag-select at **Line 8** (`SET lock_timeout='2s';` right before `ADD COLUMN sla_tier` and `CREATE OR REPLACE PROCEDURE backfill_sla_tier`), NOT at Line 26! Visually confirm Tab 4 starts with `ADD COLUMN sla_tier` + `PROCEDURE backfill_sla_tier` + `CALL` AND ends with `REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;` before saving!
> 2. **BLOCKING FIX #2 — Actually run the `sla_tier` row-count query** in Step F1 (`SELECT sla_tier, COUNT(*) FROM process_checks GROUP BY 1 ORDER BY 2 DESC;`) and read all 3 rows aloud (`424,000`, `162,500`, `13,500`).
> 3. **BLOCKING FIX #3 — Read ONLY exact values on screen (look at Data Output whenever you see `___`!):** Never read memorized numbers. Specifically: read the exact `n_dead_tup` & `sz` shown; read exact `shared hit` + `read` + `Execution Time` shown; and in Step F2 remember only `idx_pc_tenant_created_id` and `idx_pc_sla_breached_partial` show active scans (`idx_pc_critical_partial` resets to `0` after `REINDEX CONCURRENTLY` and `idx_ci_open_p1_partial` wasn't queried here).
> 4. **BLOCKING FIX #4 — Confirm EVERY check & tree refresh aloud:** State what you expect BEFORE running `pg_stat_user_tables`, confirm BOTH `REINDEX` messages explicitly, and after refreshing Object Explorer **expand** `Columns`, `Constraints`, and `Indexes` to confirm `sla_tier`, `chk_pc_sla_vals`, and `idx_pc_sla_breached_partial` appear. If a syntax error ever happens, read the exact error (e.g., *"trailing comma after `idx_scan` on line 3"*) before fixing it.
> 5. **GROWTH FIX #1 — Empty `pgAdmin 4` + Natural Goal Summary:** Close all old Query Tool tabs before Start Recording, and summarize the Goal, constraints, and plan in your own words instead of reading it verbatim.
> 6. **ZERO BRAIN-SPLIT RHYTHM (`🎤 SPEAK → ⌨️ TYPE (≤ 9 s) → 🎤 SPEAK`):** Never speak one sentence while typing a different SQL line! Every SQL block is split into tiny **5–9 second chunks**: first read the short `🎤 SAY ALOUD` summary, then type the exact `⌨️ TYPE` lines cleanly (never hitting a 15 s silence and never spelling underscores, parentheses, or semicolons!). Pause ~1.5 s after clicks; wait 2 full seconds between warm-cache Execute clicks.

---

### SECTION A — Opening Goal Statement (`00:00 – 01:15`, max 2:00)

#### Step A1 — Start Recording & Summarize Goal in Your Own Words

**🖱️ ACTION (do first):**
1. Click **Start Recording** in TaskRecorder *(pause ~1.5 s)* → click TaskRecorder's **yellow Minimize button (`-`)**.

**🎤 SAY ALOUD (with Goal Doc visible — speak naturally in your own words, DO NOT read it word-for-word!):**
> "Shown in the Chrome window in the center of the screen is the goal for the continuation of my previous PostgreSQL tuning task. We are starting from the optimized 600,000-row `process_checks` database (`V002` and its 23.6-megabyte index audit), and a junior developer's unsafe migration PR (`V003__draft_sla_migration_broken.sql`) trying to add a `NOT NULL` `sla_tier` column in one blocking transaction.
>
> My constraints are a strict 2-second `lock_timeout` on any `ACCESS EXCLUSIVE` step, zero read/write blocking during full-table validation, minimal MVCC bloat, and preserving our 30-megabyte non-PK index budget and sub-15-millisecond keyset latency. I'll review the unsafe PR in pgAdmin, build an in-place Expand-Contract migration with a fast default and batched `PROCEDURE`, prove `ShareUpdateExclusiveLock` live in `pg_locks`, recover post-backfill index bloat online with `REINDEX INDEX CONCURRENTLY`, verify zero regression on Task 1's keyset query, and save both the complete migration script and live audit CSV. Now I'll minimize Chrome and open pgAdmin 4 from the Dock."

**🖱️ ACTION:**
1. Click Chrome's **yellow Minimize button (`-`)** *(pause ~1.5 s)*.
2. Click **pgAdmin 4** in the Dock *(pause ~1.5 s — confirm ZERO old Query Tool tabs are open!)*.

---

### SECTION B — Connect, Review Unsafe PR & Baseline Health (`01:15 – 04:45`)

#### Step B1 — Connect & Open `V003__draft_sla_migration_broken.sql` (`input 3.sql`)

**🎤 SAY ALOUD:**
> "In pgAdmin's left **Object Explorer**, I'll expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables → process_checks → Indexes** to verify our clean post-Task-1 starting state."

**🖱️ ACTION:**
1. Slowly expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables → process_checks → Indexes** *(pause ~1.5 s on each expand click!)*.

**🎤 SAY ALOUD:**
> "We see only Task 1's two indexes on `process_checks`: `idx_pc_tenant_created_id` and `idx_pc_critical_partial`. Now in the top toolbar I'll click the **Query Tool** button, then click the **Open File** folder icon at the top-left of the editor to load `V003__draft_sla_migration_broken.sql` from `Downloads/pg_sql_t2`."

**🖱️ ACTION:**
1. Click **Query Tool** icon *(pause ~1.5 s)* → click **Open File** folder icon *(pause ~1.5 s)* → select **`Downloads → pg_sql_t2 → V003__draft_sla_migration_broken.sql`** → click **Open** *(pause ~1.5 s)*.
2. Scroll slowly down the draft PR.

**🎤 SAY ALOUD (pointing at the 4 hazards while scrolling):**
> "The draft PR in the center SQL editor has four production hazards inside one `BEGIN...COMMIT` block: updating all 600,000 rows in one transaction locks every row and generates 600,000 dead tuples; `SET NOT NULL` and `CHECK` without `NOT VALID` or `lock_timeout` hold `ACCESS EXCLUSIVE` for full-table scans; bare `CREATE INDEX` blocks writes and adds ~24 megabytes, breaking our 30-megabyte cap; and why reject a shadow-table swap? Because `check_incidents` holds a live FK referencing `process_checks(id)`, so swapping tables would require rebuilding Task 1's indexes, re-validating the FK, and doubling disk space. An **in-place Expand-Contract batched migration** is much safer for `process_checks`."

---

#### Step B2 — Open Working Tab 2 & Baseline Table Health, Index Size & Update Scope (Lines 1–6)

**🎤 SAY ALOUD (BEFORE typing Line 1):**
> "In the top toolbar I'll click **Query Tool** to open a clean working tab. On line 1, I'll query `pg_stat_user_tables` to baseline live tuples, dead tuples, and heap size on `process_checks`, then click the triangle **Execute script** button in the top-left Query Tool toolbar."

**⌨️ TYPE & RUN (Line 1 — ~8 s):**
1. Click **Query Tool** icon (Tab 2 opens; *pause ~1.5 s*) → click Line 1 *(pause ~1.5 s)* → type:
   ```sql
   SELECT n_live_tup, n_dead_tup, pg_size_pretty(pg_relation_size(relid)) sz FROM pg_stat_user_tables WHERE relname='process_checks';
   ```
2. Click **Execute script** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read EXACT values, then preview Lines 3–4):**
> "In **Data Output**, `process_checks` shows `___` live tuples, `___` dead tuples, and a `___` heap. Next, pressing **Enter** twice to line 3, I'll select the index name, pretty size, and scan count from `pg_stat_user_indexes` to confirm Task 1's 23.6-megabyte non-PK baseline."

**⌨️ TYPE (Line 3 — ~6 s, NO trailing comma after `idx_scan`!):**
1. Click end of Line 1 *(pause ~1.5 s)* → press **Enter** twice → type Line 3:
   ```sql
   SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
   ```

**🎤 SAY ALOUD (pause at Enter, preview Line 4):**
> "Pressing **Enter** to line 4 in the center SQL editor, I'll filter out `tenants` and primary keys so we only see non-PK indexes on `process_checks` and `check_incidents`, then highlight lines 3 and 4 and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE & RUN (Line 4 — ~6 s):**
1. Press **Enter** → type Line 4:
   ```sql
   FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
   ```
2. Drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read EXACT values, then preview Line 6):**
> "Data Output matches Task 1's audit CSV: `idx_pc_tenant_created_id` is `___`, `idx_pc_critical_partial` is `___`, and `idx_ci_open_p1_partial` is `___` — 23.6 megabytes total, leaving 6.4 megabytes under our 30-megabyte cap. Pressing **Enter** twice to line 6, I'll count how many rows deviate from `'WITHIN_SLA'` — where status is not `OK` or duration is at least 250 milliseconds — to see how many updates a fast default saves."

**⌨️ TYPE & RUN (Line 6 — ~7 s):**
1. Click end of Line 4 *(pause ~1.5 s)* → press **Enter** twice → type Line 6:
   ```sql
   SELECT COUNT(*) FILTER (WHERE status<>'OK' OR duration_ms>=250) AS to_update, COUNT(*) AS total FROM process_checks;
   ```
2. Drag-select **Line 6** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read EXACT values from Data Output!):**
> "Only `___` out of `___` rows (about 29.3 percent) need updating. Using PostgreSQL 11+ fast metadata `DEFAULT 'WITHIN_SLA'` skips 424,000 rows — over 70 percent of the table!"

---

### SECTION C — Phase 1 & Phase 2: Fast Default Column + Batched `PROCEDURE` Backfill (`04:45 – 09:15`)

#### Step C1 — Phase 1: Add `sla_tier` with `lock_timeout = '2s'` and Fast Default (Lines 8–9)

**🎤 SAY ALOUD (BEFORE typing Lines 8–9):**
> "Starting Phase 1 on line 8 in the center SQL editor, I'll set a 2-second `lock_timeout` so DDL fails fast instead of causing a lock-queue pileup, then on line 9 add `sla_tier` with `DEFAULT 'WITHIN_SLA'` — an instant metadata-only operation in PostgreSQL 11+ with zero table rewrite. Then I'll highlight lines 8 and 9 and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE & RUN (Lines 8–9 — ~7 s):**
1. Click end of Line 6 *(pause ~1.5 s)* → press **Enter** twice → type Lines 8–9:
   ```sql
   SET lock_timeout='2s';
   ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';
   ```
2. Drag-select **Lines 8–9** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read actual execution time from bottom status bar!):**
> "Finished in `___` milliseconds — well under our 2-second lock limit with no heap rewrite."

---

#### Step C2 — Phase 2: Create & Call Batched `PROCEDURE backfill_sla_tier` (Split into 3 Tiny Chunks!)

**🎤 SAY ALOUD (Chunk 1 — BEFORE typing Lines 11–14):**
> "Now Phase 2: I'm using a `PL/pgSQL` `PROCEDURE` instead of a `DO` block because a procedure can `COMMIT` after each 25,000-ID batch, releasing row locks and limiting transaction bloat. On line 11, I'll define `backfill_sla_tier`, declare our loop pointer `v_id` and `v_max`, and read the maximum ID from `process_checks`."

**⌨️ TYPE CHUNK 1 (Lines 11–14 — ~8 s):**
1. Click end of Line 9 *(pause ~1.5 s)* → press **Enter** twice → type Lines 11–14:
   ```sql
   CREATE OR REPLACE PROCEDURE backfill_sla_tier(p_batch INT) LANGUAGE plpgsql AS $$
   DECLARE v_id BIGINT := 1; v_max BIGINT;
   BEGIN
     SELECT MAX(id) INTO v_max FROM process_checks;
   ```

**🎤 SAY ALOUD (Chunk 2 — PAUSE & preview Lines 15–18):**
> "Next, I'll open the `WHILE` loop and write the chunked `UPDATE`: setting `sla_tier` to `BREACHED` when `status` is `CRITICAL` or `duration_ms` is at least 1500, and `AT_RISK` otherwise — restricted to the current ID batch and only the 176,000 non-default rows."

**⌨️ TYPE CHUNK 2 (Lines 15–18 — ~9 s):**
1. Press **Enter** → type Lines 15–18:
   ```sql
     WHILE v_id <= v_max LOOP
       UPDATE process_checks
       SET sla_tier = CASE WHEN status='CRITICAL' OR duration_ms>=1500 THEN 'BREACHED' ELSE 'AT_RISK' END
       WHERE id BETWEEN v_id AND v_id + p_batch - 1 AND (status<>'OK' OR duration_ms>=250);
   ```

**🎤 SAY ALOUD (Chunk 3 — PAUSE & preview Lines 19–22):**
> "Now I'll add `COMMIT` inside the loop in the center SQL editor to release row locks after each batch, advance `v_id` by `p_batch`, close the loop and procedure, then highlight lines 11 through 22 and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE CHUNK 3 & RUN (Lines 19–22 — ~5 s):**
1. Press **Enter** → type Lines 19–22:
   ```sql
       COMMIT;
       v_id := v_id + p_batch;
     END LOOP;
   END; $$;
   ```
2. Drag-select **Lines 11–22** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (BEFORE typing Line 24):**
> "The procedure compiled cleanly. Two lines below on line 24 in the center SQL editor, I'll call `backfill_sla_tier(25000)` to run all 24 committed batches, highlight line 24, and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE & RUN (Line 24 — ~3 s):**
1. Press **Enter** twice → type `CALL backfill_sla_tier(25000);` → drag-select Line 24 *(pause ~1.5 s)* → click **Execute** *(wait ~1.5 s after completion)*.

**🎤 SAY ALOUD (read actual timing, then check bloat on Line 1!):**
> "All 24 batches completed in `___`. Now I'll scroll to line 1 and re-run `pg_stat_user_tables` — I expect heap size to have grown from 92 megabytes due to the 176,000 non-HOT row updates, and let's see what `n_dead_tup` reports."

**🖱️ ACTION:**
1. Scroll to Line 1 → drag-select **Line 1** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (READ THE EXACT NUMBERS SHOWN ON SCREEN — NEVER SAY 176,000 IF SCREEN SHOWS 0!):**
> "In **Data Output**, heap size grew from `92 MB` to `___` (proving the 176,000 non-HOT row updates landed on new heap pages, still far less than doubling the table to ~184 MB), `n_live_tup` is `___`, and `n_dead_tup` currently shows `___` *(if `0`, note stats flush asynchronously or autovacuum already began sweeping; if `176,000`, note those dead tuples will be cleared by non-blocking `VACUUM ANALYZE`)*."

---

### SECTION D — Phase 3: Two-Phase `NOT VALID` / `VALIDATE`, Live `pg_locks` & Zero-Scan `SET NOT NULL` (`09:15 – 13:15`)

#### Step D1 — Add `NOT VALID` Constraints Under `lock_timeout = '2s'` (Lines 26–28)

**🎤 SAY ALOUD (Chunk 1 — BEFORE typing Lines 26–27):**
> "Scrolling to the bottom for Phase 3: I'll set our 2-second `lock_timeout` and add our first `NOT VALID` check constraint `chk_pc_sla_nn` checking `sla_tier IS NOT NULL`, which lets PostgreSQL 12+ skip the table scan during `SET NOT NULL` later."

**⌨️ TYPE CHUNK 1 (Lines 26–27 — ~7 s):**
1. Scroll to bottom → press **Enter** twice → type Lines 26–27:
   ```sql
   SET lock_timeout='2s';
   ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_nn CHECK (sla_tier IS NOT NULL) NOT VALID;
   ```

**🎤 SAY ALOUD (Chunk 2 — PAUSE & preview Line 28):**
> "Next on line 28 in the center SQL editor, I'll add `chk_pc_sla_vals` as `NOT VALID` restricting values to `BREACHED`, `AT_RISK`, and `WITHIN_SLA` — metadata-only under 2 milliseconds — then highlight lines 26 through 28 and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE CHUNK 2 & RUN (Line 28 — ~7 s):**
1. Press **Enter** → type Line 28:
   ```sql
   ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_vals CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA')) NOT VALID;
   ```
2. Drag-select **Lines 26–28** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

---

#### Step D2 — Prove Live `ShareUpdateExclusiveLock` in `pg_locks` During `VALIDATE CONSTRAINT`

**🎤 SAY ALOUD (BEFORE typing the 4-line `pg_locks` block):**
> "Next, I'll prove live in `pg_locks` that `VALIDATE CONSTRAINT` never blocks reads or writes. Two lines below, I'll open a `BEGIN` block, validate `chk_pc_sla_nn`, query `pg_locks` for my backend PID on `process_checks`, and add `COMMIT` on line 4 — executing only the first three lines first so we inspect the active lock before committing."

**⌨️ TYPE & RUN (4 lines — ~9 s):**
1. Press **Enter** twice → type:
   ```sql
   BEGIN;
   ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_nn;
   SELECT mode, granted FROM pg_locks WHERE pid=pg_backend_pid() AND relation='process_checks'::regclass;
   COMMIT;
   ```
2. Drag-select **ONLY the first 3 lines (`BEGIN;` through `SELECT mode...;`)** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (hovering over `ShareUpdateExclusiveLock` in Data Output):**
> "Data Output at the bottom proves `VALIDATE CONSTRAINT` is non-blocking: the ONLY lock held during the 600,000-row scan is **`ShareUpdateExclusiveLock`** (`granted = true`) — zero `AccessExclusiveLock`, so reads and writes stay online. In the center SQL editor, I'll highlight `COMMIT;` and click **Execute** in the top-left Query Tool toolbar to close the transaction."

**🖱️ ACTION:**
1. Drag-select **only `COMMIT;`** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

---

#### Step D3 — Validate Enum Values + PG12+ Zero-Scan `SET NOT NULL` Promotion

**🎤 SAY ALOUD (Chunk 1 — BEFORE typing Lines 1–2):**
> "Two lines below, I'll validate `chk_pc_sla_vals` under the same non-blocking lock, and re-assert our 2-second `lock_timeout`."

**⌨️ TYPE CHUNK 1 (2 lines — ~5 s):**
1. Press **Enter** twice → type:
   ```sql
   ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_vals;
   SET lock_timeout='2s';
   ```

**🎤 SAY ALOUD (Chunk 2 — PAUSE & preview Lines 3–4):**
> "Now in the center SQL editor I'll promote `sla_tier` to `NOT NULL` — skipping the table scan completely in PostgreSQL 12+ because `chk_pc_sla_nn` is already validated — drop the redundant `chk_pc_sla_nn` constraint, highlight all four lines, and click **Execute** in the top-left Query Tool toolbar."

**⌨️ TYPE CHUNK 2 & RUN (2 lines — ~6 s):**
1. Press **Enter** → type:
   ```sql
   ALTER TABLE process_checks ALTER COLUMN sla_tier SET NOT NULL;
   ALTER TABLE process_checks DROP CONSTRAINT chk_pc_sla_nn;
   ```
2. Drag-select those 4 lines *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read actual completion timing from status bar):**
> "Completed in `___` — `sla_tier` is now strictly `NOT NULL` and constrained with zero blocking table scan."

---

### SECTION E — Phase 4: Partial Breach Index, Bloat Check & Online `REINDEX CONCURRENTLY` (`13:15 – 17:15`)

#### Step E1 — Create Partial Breach Index (`CONCURRENTLY`) + Non-Blocking `VACUUM ANALYZE`

**🎤 SAY ALOUD (Chunk 1 — BEFORE typing Lines 1–2):**
> "Instead of the draft PR's full `sla_tier` index (~24 megabytes), only 2.25 percent of rows are `BREACHED`. Two lines below, I'll define a partial covering index `idx_pc_sla_breached_partial` using `CONCURRENTLY` on `created_at DESC, id DESC`."

**⌨️ TYPE CHUNK 1 (2 lines — ~6 s):**
1. Press **Enter** twice → type:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial
   ON process_checks (created_at DESC, id DESC)
   ```

**🎤 SAY ALOUD (Chunk 2 — PAUSE & preview Line 3 + `VACUUM ANALYZE`):**
> "Pressing **Enter**, I'll add `INCLUDE (tenant_id, process_name, duration_ms)` so dashboard queries get an Index Only Scan, filtered strictly to `WHERE sla_tier = 'BREACHED'`, plus non-blocking `VACUUM ANALYZE process_checks` below it — never `VACUUM FULL`, which takes `ACCESS EXCLUSIVE`. I'll run each statement individually outside any transaction."

**⌨️ TYPE CHUNK 2 & RUN (2 lines — ~6 s):**
1. Press **Enter** → type:
   ```sql
   INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier='BREACHED';

   VACUUM ANALYZE process_checks;
   ```
2. Drag-select **ONLY** the 3-line `CREATE INDEX CONCURRENTLY` statement *(pause ~1.5 s)* → click **Execute** *(wait for completion)*.
3. Drag-select **ONLY** `VACUUM ANALYZE process_checks;` *(pause ~1.5 s)* → click **Execute** *(wait for completion)*.

---

#### Step E2 — Check Table Health & Catch Second-Order B-Tree Bloat on Task 1's Index

**🎤 SAY ALOUD (state expectation BEFORE running Line 1!):**
> "Scrolling to the top of Tab 2, I'll re-run line 1 (`pg_stat_user_tables`) — I expect `n_dead_tup` to be near zero after `VACUUM ANALYZE` while heap size remains `120 MB` — and then run lines 3 and 4 (`pg_stat_user_indexes`) to verify our 30-megabyte secondary-index cap."

**🖱️ ACTION:**
1. Scroll to top → drag-select **Line 1** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (READ EXACT Line 1 output before moving to Lines 3–4!):**
> "Confirmed in **Data Output** at the bottom: `n_live_tup` is `___`, `n_dead_tup` is `___`, and heap size is `___`. In the center SQL editor, I'll highlight lines 3 and 4 and click **Execute** in the top-left Query Tool toolbar to inspect non-PK index sizes."

**🖱️ ACTION:**
1. Drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (hovering over `idx_pc_tenant_created_id` = `41 MB` — read exact sizes!):**
> "Look at **Data Output** — even though `VACUUM ANALYZE` cleaned heap tuples, our 176,000 non-HOT updates bloated Task 1's `idx_pc_tenant_created_id` from `23 MB` to `___` (`41 MB`) and doubled `idx_pc_critical_partial` to `___` (`1,136 kB`), pushing total non-PK indexes to ~43 megabytes — breaking Task 1's 30-megabyte cap! Because `VACUUM` doesn't shrink bloated B-trees and bare `REINDEX` blocks writes, I'll scroll to the bottom and run **`REINDEX INDEX CONCURRENTLY`** on each bloated index one at a time."

**⌨️ TYPE & RUN (2 lines — ~6 s):**
1. Scroll to bottom of Tab 2 → press **Enter** twice → type:
   ```sql
   REINDEX INDEX CONCURRENTLY idx_pc_tenant_created_id;
   REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;
   ```
2. Drag-select **ONLY** `REINDEX INDEX CONCURRENTLY idx_pc_tenant_created_id;` *(pause ~1.5 s)* → click **Execute** *(wait for `REINDEX` message!)*.

**🎤 SAY ALOUD (confirm FIRST reindex, then explicitly name SECOND reindex!):**
> "The **Messages** panel at the bottom confirms `REINDEX` succeeded for `idx_pc_tenant_created_id`. Next, in the center SQL editor, I will drag-select `REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;` and click **Execute** in the top-left Query Tool toolbar to shrink the bloated `CRITICAL` partial index online."

**🖱️ ACTION:**
1. Drag-select **ONLY** `REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;` *(pause ~1.5 s)* → click **Execute** *(wait for `REINDEX` message!)*.

**🎤 SAY ALOUD:**
> "Messages confirms `REINDEX` succeeded for `idx_pc_critical_partial` as well."

---

### SECTION F — Run ALL Verification Checks, Export Audit CSV & Save COMPLETE `V003` SQL (`17:15 – 21:00`)

#### Step F1 — Verify `sla_tier` Row Counts, `< 1 ms` SLA Breach Scan & Task 1 Keyset Regression

**🎤 SAY ALOUD (Chunk 1 — BEFORE typing the `sla_tier` count query):**
> "Two lines below, I'll run a `GROUP BY` count on `sla_tier` to confirm all 600,000 rows are populated with zero `NULL`s."

**⌨️ TYPE & RUN CHUNK 1 (1 line — ~5 s):**
1. Press **Enter** twice → type and highlight ONLY this line → click **Execute** *(pause ~1.5 s)*:
   ```sql
   SELECT sla_tier, COUNT(*) FROM process_checks GROUP BY 1 ORDER BY 2 DESC;
   ```

**🎤 SAY ALOUD (read ALL 3 rows from Data Output, then preview the `EXPLAIN` query!):**
> "In **Data Output** at the bottom, all 600,000 rows are cleanly populated: `WITHIN_SLA` has `___` rows, `AT_RISK` has `___` rows, and `BREACHED` has `___` rows. Two lines below in the center SQL editor, I'll run `EXPLAIN (ANALYZE, BUFFERS)` on our new `BREACHED` SLA dashboard query twice with a two-second pause using **Execute** in the top-left Query Tool toolbar to verify an Index Only Scan with zero heap fetches."

**⌨️ TYPE & RUN CHUNK 2 (4 lines — ~9 s):**
1. Press **Enter** twice → type:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS)
   SELECT id, tenant_id, process_name, duration_ms, created_at FROM process_checks
   WHERE sla_tier='BREACHED' AND created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
   ORDER BY created_at DESC, id DESC LIMIT 50;
   ```
2. Drag-select that query *(pause ~1.5 s)* → click **Execute** → **WAIT 2 FULL SECONDS** → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (READ EXACT `Execution Time` AND `Buffers` ON SCREEN!):**
> "In **Data Output**: **`Index Only Scan using idx_pc_sla_breached_partial`**, **`Heap Fetches: 0`**, buffers showing `___`, and Execution Time `___` milliseconds — far below our 15-millisecond SLA."

**🎤 SAY ALOUD:**
> "Now I'll click **Query Tool** in the top toolbar to open Tab 3, click **Open File** to load Task 1's `V002__process_checks_index_and_keyset.sql` from `Downloads/pg_sql_t2`, and run Task 1's keyset pagination query twice with a two-second pause to verify zero regression."

**🖱️ ACTION:**
1. Click **Query Tool** icon (Tab 3) *(pause ~1.5 s)* → click **Open File** *(pause ~1.5 s)* → open **`Downloads/pg_sql_t2/V002__process_checks_index_and_keyset.sql`** *(pause ~1.5 s)*.
2. Drag-select Task 1's keyset `EXPLAIN (ANALYZE, BUFFERS) SELECT ... LIMIT 25;` *(pause ~1.5 s)* → click **Execute** → **WAIT 2 FULL SECONDS** → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (READ EXACT `Execution Time` AND `Buffers` ON SCREEN!):**
> "Task 1's keyset query uses **`Index Scan using idx_pc_tenant_created_id`** with buffers `___` and Execution Time `___` milliseconds — zero regression after our migration and reindex."

---

#### Step F2 — Re-Run Index Audit (`24.65 MB < 30 MB`), Export CSV & Save COMPLETE Phases 1–4 `V003` SQL

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I'll click **Tab 2**, scroll to lines 3 and 4 in the center SQL editor, highlight lines 3 and 4, and click **Execute** in the top-left Query Tool toolbar to confirm our final secondary index footprint after `REINDEX INDEX CONCURRENTLY`."

**🖱️ ACTION:**
1. Click **Tab 2** *(pause ~1.5 s)* → scroll to Lines 3–4 → drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (READ EXACT SIZES & EXACT `idx_scan` COUNTS FROM SCREEN!):**
> "In **Data Output** at the bottom, `idx_pc_tenant_created_id` shrank right back from `41 MB` to **`23 MB`** (`idx_scan = ___`), `idx_pc_sla_breached_partial` is **`848 kB`** (`idx_scan = ___`), `idx_pc_critical_partial` shrank back to **`576 kB`** (`idx_scan = ___`, reset after concurrent reindex), and `idx_ci_open_p1_partial` is **`32 kB`** (`idx_scan = ___`, not queried during the migration) — **`24.65 MB` total**, strictly under Task 1's 30-megabyte cap! In the Data Output toolbar at the bottom-left, I'll click **Save results to file** to export `migration_lock_and_bloat_audit.csv` into `Downloads/pg_sql_t2`."

**🖱️ ACTION:**
1. Click **Save results to file (Download CSV)** icon *(pause ~1.5 s)* → save as **`migration_lock_and_bloat_audit.csv`** inside **`~/Downloads/pg_sql_t2/`** *(pause ~1.5 s)*.

> [!CAUTION]
> **⚠️ BLOCKING FIX #1 FROM REVIEW #1 — CHECK LINE 8 BEFORE COPYING!**
> Scroll UP to **Line 8** (`SET lock_timeout='2s';` right BEFORE `ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';`) — DO NOT start at Line 26!
> Your copy MUST include **ALL 4 PHASES**:
> - Phase 1: `SET lock_timeout='2s';` + `ALTER TABLE ... ADD COLUMN sla_tier ... DEFAULT 'WITHIN_SLA';`
> - Phase 2: `CREATE OR REPLACE PROCEDURE backfill_sla_tier ...` + `CALL backfill_sla_tier(25000);`
> - Phase 3: `NOT VALID` constraints + `VALIDATE` + `SET NOT NULL` + `DROP CONSTRAINT chk_pc_sla_nn`
> - Phase 4: `CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial` + `VACUUM ANALYZE` + both `REINDEX INDEX CONCURRENTLY`!

**🎤 SAY ALOUD:**
> "Now I will scroll to **line 8** in Tab 2 — starting right at Phase 1 (`SET lock_timeout='2s';` and `ADD COLUMN sla_tier`) — and drag-select all the way down through Phase 2 (`backfill_sla_tier` and `CALL`), Phase 3 (`NOT VALID`, `VALIDATE`, and `SET NOT NULL`), and Phase 4 (`idx_pc_sla_breached_partial`, `VACUUM ANALYZE`, and both `REINDEX INDEX CONCURRENTLY` statements), right-click and **Copy**."

**🖱️ ACTION:**
1. Scroll to **Line 8** → drag-select from **Line 8** (`SET lock_timeout='2s';` before `ADD COLUMN sla_tier`) down through **`REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;`** *(pause ~1.5 s)* → right-click → **Copy** *(pause ~1.5 s)*.
2. Click **Query Tool** icon (Tab 4) *(pause ~1.5 s)* → right-click Line 1 → **Paste** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (scroll Tab 4 briefly to visually confirm ALL 4 PHASES are present before saving!):**
> "Checking Tab 4 from line 1 down: Phase 1 (`ADD COLUMN sla_tier` with default), Phase 2 (`CREATE OR REPLACE PROCEDURE backfill_sla_tier` and `CALL`), Phase 3 (two-phase constraints and `SET NOT NULL`), and Phase 4 (partial breach index, `VACUUM ANALYZE`, and both `REINDEX INDEX CONCURRENTLY` statements) are all included. Now I'll click the floppy-disk **Save File** button in the top-left toolbar to save `V003__zero_downtime_sla_tier_migration.sql` inside `Downloads/pg_sql_t2`."

**🖱️ ACTION:**
1. Click **Save File** (floppy disk) icon *(pause ~1.5 s)* → save as **`V003__zero_downtime_sla_tier_migration.sql`** inside **`~/Downloads/pg_sql_t2/`** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (REFRESH AND EXPAND EACH TREE NODE TO CONFIRM ON CAMERA!):**
> "Finally, in the left **Object Explorer**, I'll refresh and expand **Columns**, **Constraints**, and **Indexes** under `process_checks` to visually confirm our schema changes."

**🖱️ ACTION:**
1. Right-click **`process_checks → Columns → Refresh`** *(pause ~1.5 s)* → expand **Columns** *(pause ~1.5 s, hover over `sla_tier`)*.
2. Right-click **`process_checks → Constraints → Refresh`** *(pause ~1.5 s)* → expand **Constraints** *(pause ~1.5 s, hover over `chk_pc_sla_vals`)*.
3. Right-click **`process_checks → Indexes → Refresh`** *(pause ~1.5 s)* → expand **Indexes** *(pause ~1.5 s, hover over `idx_pc_sla_breached_partial`)*.

**🎤 SAY ALOUD:**
> "Object Explorer confirms `sla_tier` appears under Columns, `chk_pc_sla_vals` appears under Constraints (with temporary `chk_pc_sla_nn` gone), and `idx_pc_sla_breached_partial` appears alongside Task 1's two indexes under Indexes."

---

### SECTION G — Concise Verbal Epilogue (`21:00 – 22:45`, ≤ 4:00, ZERO typing!)

**🖱️ ACTION:**
1. Click **Tab 2** so the final 4-row (`24.65 MB`) audit output in **Data Output** is visible while speaking.

**🎤 SAY ALOUD (read ONLY exact values you actually observed!):**
> "All acceptance criteria are verified live: `process_checks` now has a validated `NOT NULL` `sla_tier` column populated across all 600,000 rows (`424,000` `WITHIN_SLA`, `162,500` `AT_RISK`, `13,500` `BREACHED`), every `ACCESS EXCLUSIVE` step ran in milliseconds under `lock_timeout = '2s'`, `VALIDATE CONSTRAINT` held only `ShareUpdateExclusiveLock` in `pg_locks`, the new SLA-breach query used `Index Only Scan` with `Heap Fetches: 0`, Task 1's keyset pagination showed zero regression, total non-PK index footprint is 24.65 megabytes — under our 30-megabyte cap — and both the complete 4-phase `V003__zero_downtime_sla_tier_migration.sql` and `migration_lock_and_bloat_audit.csv` are saved in `Downloads/pg_sql_t2`.
>
> The four key decisions were: in-place Expand-Contract over a shadow-table swap due to the live FK from `check_incidents`; PG11+ fast default plus a batched `PROCEDURE` committing 25,000-ID chunks to skip 424,000 default rows; proving `ShareUpdateExclusiveLock` via two-phase `NOT VALID`/`VALIDATE` before PG12+ zero-scan `SET NOT NULL`; and catching the non-HOT B-tree bloat on Task 1's index (`23 MB` → `41 MB`) and shrinking it back online with `REINDEX INDEX CONCURRENTLY` rather than blocking `VACUUM FULL`.
>
> One limitation: on a 100M+ row production table, we'd add brief `pg_sleep` pacing between batches to protect replica lag and tune `fillfactor`. Next in this chain, Task 3 will partition `process_checks` monthly with concurrent archival. The mistake novices make is assuming `VACUUM` shrinks bloated B-tree indexes or running bare `SET NOT NULL` without `lock_timeout`, risking outages and blown storage budgets. Thank you."

**🖱️ ACTION (to finish):**
1. Click **TaskRecorder** in the Dock *(pause ~1.5 s)* → click **Stop Recording** → wait until **Idle**.

---

## Part 5: Packaging Blueprint (`Deliverables.zip`, `Metadata.rtf`, Studio Fields)

### 5.1 `Deliverables.zip`
```text
Deliverables/
├── input 1.sql           <-- V002__process_checks_index_and_keyset.sql (parent Task 1 final output 1 — unchanged!)
├── input 2.csv           <-- index_footprint_and_stats_audit.csv (parent Task 1 final output 2 — unchanged!)
├── input 3.sql           <-- V003__draft_sla_migration_broken.sql (Gemini head start — unchanged!)
├── final output 1.sql    <-- V003__zero_downtime_sla_tier_migration.sql (saved from pgAdmin)
└── final output 2.csv    <-- migration_lock_and_bloat_audit.csv (exported from pgAdmin)
```
Upload **4 items** separately: `video.mp4`, `recording_TIMESTAMP.zip`, `Deliverables.zip`, and `Metadata.rtf`.

### 5.2 Input & Artifact Files Card (Studio)
- Tick **BOTH** **`Earlier work`** AND **`AI-generated file`**:
  - **Earlier work:** `input 1.sql` (`V002__process_checks_index_and_keyset.sql`) and `input 2.csv` (`index_footprint_and_stats_audit.csv`) — final outputs from parent Task 1 (`5sq4249e`).
  - **AI-generated file:** `input 3.sql` (`V003__draft_sla_migration_broken.sql`) — Gemini, synthetic PII-free unsafe draft PR migration adding `sla_tier` with 4 production hazards and our 2s lock / 30 MB constraints.
- Final Notes source line: `AI-generated before recording` (plus parent task link `5sq4249e`).
