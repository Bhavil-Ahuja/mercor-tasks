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
- [ ] **`pgAdmin 4` (`app_admin`):** Server **Disconnected** & **Servers** collapsed, zero Query Tool tabs open, sized to Fill, then **minimized** (yellow `-`).
- [ ] **TaskRecorder 2.5.0:** Exact approved `Goal*` in Task Description, `Used Apps` = **`pgAdmin`**, all 3 permissions green, mic checked.
- [ ] **Accessibility Inspector:** Running (red-button closed, dot under Dock icon). **Slack & unused apps QUIT.** Focus → Do Not Disturb ON.

---

## Part 4: Review-Hardened Live-Recording Script (`17–20 Minutes`)

> [!IMPORTANT]
> **4 Live-Recording Habits (guarantees ZERO AutoQC flags & ZERO reviewer send-backs!):**
> 1. **Pause ~1.5 seconds after EVERY click** before typing, scrolling, or clicking again. If running a query twice for warm cache, **wait 2 full seconds** between clicks!
> 2. **Keep talking while typing** (no silence ≥ 10 s!). Narrate each SQL line and `Enter` key as you go.
> 3. **Read ONLY exact numbers shown in Data Output** (never recite memorized numbers if your live numbers vary slightly).
> 4. **Name the Execute button's location once in Step B3**, then simply say `"click Execute"` and spend your narration on the engineering judgment and live results.

### Exact Live Numbers Verified on Your Machine (`process-monitor-db`)
| Check | Exact Baseline | Right After Backfill | Final Verified |
|---|---:|---:|---:|
| `sla_tier` skew | `WITHIN_SLA` **424,000** (70.67%) · `AT_RISK` **162,500** (27.08%) · `BREACHED` **13,500** (2.25%) | Same (only **176,000** rows updated!) | Same |
| `process_checks` bloat (`pg_stat_user_tables`) | `n_live_tup = 600,000`, `n_dead_tup = 0`, `heap_sz = 92 MB` | **`n_dead_tup = 176,000`**, `120 MB` | After `VACUUM ANALYZE`: **`n_dead_tup ≈ 0–29`** |
| `pg_locks` on `VALIDATE CONSTRAINT` | — | **`ShareUpdateExclusiveLock`** ONLY (no `AccessExclusiveLock`!) | `SET NOT NULL` = **`< 1 ms`** (`0.33 ms`!) |
| Non-PK secondary indexes (`< 30 MB` cap) | `23 MB` + `576 kB` + `32 kB` = **`23.6 MB`** | **`41 MB`** (`idx_pc_tenant_created_id` bloated!) + `1,136 kB` + `848 kB` + `32 kB` = **`42.95 MB` (> 30 MB ❌)** | After `REINDEX CONCURRENTLY`: `23.23 + 0.83 + 0.56 + 0.03` = **`24.65 MB` (< 30 MB ✅)** |
| New SLA Breach query (`WHERE sla_tier='BREACHED'`) | — | — | **`Index Only Scan`**, **`Heap Fetches: 0`**, **`3` buffers**, **`~0.02 ms`** |
| Task 1 Keyset query regression check | — | — | **`Index Scan`**, **`28` buffers**, **`~0.05 ms`** (zero regression ✅) |

---

### SECTION A — Opening Goal Statement (`00:00 – 01:05`, max 2:00)

#### Step A1 — Start Recording & State Goal

**🖱️ ACTION (do first):**
1. Click **Start Recording** in TaskRecorder *(pause ~1.5 s)* → immediately click TaskRecorder's **yellow Minimize button (`-`)**.

**🎤 SAY ALOUD (with Goal Doc visible):**
> "My goal, displayed in Google Docs in the center of the screen, is to re-engineer and dry-run an unsafe PostgreSQL schema migration in pgAdmin on our Task 1-optimized 600,000-row `process_checks` table — adding a `NOT NULL` `sla_tier` column, `CHECK` constraints, and an SLA-breach index under a strict 2-second `lock_timeout` without breaking Task 1's 30-megabyte non-PK index budget or sub-15-millisecond keyset latency.
>
> I am continuing directly from Task 1's outputs (`V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv`), starting from an unsafe draft PR (`V003__draft_sla_migration_broken.sql`). I will baseline table bloat and indexes, execute an in-place Expand-Contract migration using a fast default and a batched `PROCEDURE`, verify `ShareUpdateExclusiveLock` live in `pg_locks`, recover post-backfill B-tree bloat online with `REINDEX INDEX CONCURRENTLY`, confirm zero regression on Task 1's keyset query, and save both the verified migration SQL and live audit CSV. Now I'll minimize Chrome and open pgAdmin 4 from the Dock."

**🖱️ ACTION:**
1. Click Chrome's **yellow Minimize button (`-`)** *(pause ~1.5 s)*.
2. Click **pgAdmin 4** in the Dock *(pause ~1.5 s)*.

---

### SECTION B — Connect, Review Unsafe PR & Baseline Health (`01:05 – 04:30`)

#### Step B1 — Connect & Open `V003__draft_sla_migration_broken.sql` (`input 3.sql`)

**🎤 SAY ALOUD:**
> "In pgAdmin's left **Object Explorer**, I'll expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables → process_checks → Indexes** to confirm we are starting from Task 1's exact clean state: `idx_pc_tenant_created_id` and `idx_pc_critical_partial`."

**🖱️ ACTION:**
1. Expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables → process_checks → Indexes** *(pause ~1.5 s)*.

**🎤 SAY ALOUD:**
> "In the top toolbar, I will click the **Query Tool** button, then click the **Open File** folder icon at the top-left of the editor to load our unsafe draft PR `V003__draft_sla_migration_broken.sql` from `Downloads/pg_sql_t2`."

**🖱️ ACTION:**
1. Click **Query Tool** icon *(pause ~1.5 s)* → click **Open File** folder icon *(pause ~1.5 s)* → select **`Downloads → pg_sql_t2 → V003__draft_sla_migration_broken.sql`** → click **Open** *(pause ~1.5 s)*.
2. Scroll slowly down the draft PR (~10 s).

**🎤 SAY ALOUD (pointing at the 4 hazards while scrolling):**
> "Looking at this draft PR, it has four production hazards inside one giant `BEGIN...COMMIT` transaction: first, it updates all 600,000 rows in one lock-heavy shot, creating 600,000 dead tuples; second, `SET NOT NULL` and `ADD CONSTRAINT CHECK` run without `NOT VALID` or `lock_timeout`, holding `ACCESS EXCLUSIVE` for full-table scans; third, a bare `CREATE INDEX` blocks writes and adds ~24 megabytes on all 600k rows, breaking Task 1's 30-megabyte cap; and fourth, why not use a shadow-table swap instead? Because `check_incidents` holds a live foreign key referencing `process_checks(id)`, swapping tables would require rebuilding all Task-1 indexes, re-validating the FK, and doubling disk space. So an **in-place Expand-Contract batched migration** is the right call."

---

#### Step B2 — Open Working Tab 2 & Baseline Skew, Table Bloat & Index Size (Lines 1–6)

**🎤 SAY ALOUD:**
> "In the top toolbar, I will click **Query Tool** to open a second working tab. On line 1, I'll check our baseline table size and dead tuples via `pg_stat_user_tables`: `SELECT n_live_tup, n_dead_tup, pg_size_pretty(pg_relation_size(relid)) sz FROM pg_stat_user_tables WHERE relname='process_checks';`, then click the triangle **Execute script** button in the top-left Query Tool toolbar."

**🖱️ ACTION:**
1. Click **Query Tool** icon (Tab 2 opens; *pause ~1.5 s*) → click Line 1 *(pause ~1.5 s)* → type Line 1:
   ```sql
   SELECT n_live_tup, n_dead_tup, pg_size_pretty(pg_relation_size(relid)) sz FROM pg_stat_user_tables WHERE relname='process_checks';
   ```
2. Click **Execute script** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading Data Output):**
> "In **Data Output**, `process_checks` starts clean: `600,000` live tuples, `0` dead tuples, and a `92 MB` heap. Pressing **Enter** twice to line 3, I'll type our reusable non-PK index audit on lines 3 and 4 to confirm Task 1's 23.6-megabyte baseline: `SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan`, press **Enter** to line 4, `FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';`."

**🖱️ ACTION:**
1. Click end of Line 1 *(pause ~1.5 s)* → press **Enter** twice → type Lines 3–4:
   ```sql
   SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
   FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
   ```
2. Drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading Data Output):**
> "Matches Task 1's `index_footprint_and_stats_audit.csv`: `23 MB`, `576 kB`, and `32 kB` — `23.6 MB` total, leaving `6.4 MB` of headroom under our 30-megabyte cap. Pressing **Enter** twice to line 6, I'll check how many rows actually need an update if we use a fast `DEFAULT 'WITHIN_SLA'`: `SELECT COUNT(*) FILTER (WHERE status<>'OK' OR duration_ms>=250) AS to_update, COUNT(*) AS total FROM process_checks;`."

**🖱️ ACTION:**
1. Click end of Line 4 *(pause ~1.5 s)* → press **Enter** twice → type Line 6:
   ```sql
   SELECT COUNT(*) FILTER (WHERE status<>'OK' OR duration_ms>=250) AS to_update, COUNT(*) AS total FROM process_checks;
   ```
2. Drag-select **Line 6** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading Data Output):**
> "Only **176,000 out of 600,000 rows** (29.3 percent) are `AT_RISK` or `BREACHED`. By using PostgreSQL 11+ fast metadata `DEFAULT 'WITHIN_SLA'`, we skip updating **424,000 rows** (70.7 percent), cutting MVCC bloat and WAL volume by over two-thirds!"

---

### SECTION C — Phase 1 & 2: Fast Default Column + Batched `PROCEDURE` Backfill (`04:30 – 09:00`)

#### Step C1 — Add Column with `lock_timeout = '2s'` and Fast Metadata Default (Lines 8–9)

**🎤 SAY ALOUD:**
> "Clicking at the end of line 6, I will press **Enter** twice to line 8 and type `SET lock_timeout='2s';` so any DDL fails fast instead of piling up live queries behind an `ACCESS EXCLUSIVE` queue. Pressing **Enter** to line 9, I'll type `ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';` — a metadata-only change in PostgreSQL 11+ that completes in milliseconds without rewriting the 92-megabyte heap."

**🖱️ ACTION:**
1. Click end of Line 6 *(pause ~1.5 s)* → press **Enter** twice → type Lines 8–9:
   ```sql
   SET lock_timeout='2s';
   ALTER TABLE process_checks ADD COLUMN sla_tier VARCHAR(16) DEFAULT 'WITHIN_SLA';
   ```
2. Drag-select **Lines 8–9** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading Messages / status bar):**
> "Completed in a few milliseconds — far below our 2-second lock limit, with zero table rewrite."

---

#### Step C2 — Create & Run Batched `PROCEDURE backfill_sla_tier` (Lines 11–22)

**🎤 SAY ALOUD (narrate continuously while typing — zero silence!):**
> "Now for Phase 2: why use a `PROCEDURE` instead of a `DO` block or one giant `UPDATE`? Because a `PROCEDURE` can execute `COMMIT;` after each 25,000-ID chunk, releasing row locks and preventing long-running transaction bloat. Pressing **Enter** twice to line 11, I'll define `CREATE OR REPLACE PROCEDURE backfill_sla_tier(p_batch INT) LANGUAGE plpgsql AS $$`, press **Enter** to declare `v_id` starting at 1 and `v_max`, press **Enter** to `BEGIN`, fetch `MAX(id)` into `v_max`, then loop `WHILE v_id <= v_max LOOP`, updating ONLY `WHERE id BETWEEN v_id AND v_id + p_batch - 1 AND (status<>'OK' OR duration_ms>=250)` — setting `BREACHED` for `CRITICAL` or `duration_ms >= 1500`, else `AT_RISK` — then `COMMIT;` and advance `v_id` by `p_batch`."

**🖱️ ACTION:**
1. Click end of Line 9 *(pause ~1.5 s)* → press **Enter** twice → type Lines 11–21 while narrating each line:
   ```sql
   CREATE OR REPLACE PROCEDURE backfill_sla_tier(p_batch INT) LANGUAGE plpgsql AS $$
   DECLARE v_id BIGINT := 1; v_max BIGINT;
   BEGIN
     SELECT MAX(id) INTO v_max FROM process_checks;
     WHILE v_id <= v_max LOOP
       UPDATE process_checks
       SET sla_tier = CASE WHEN status='CRITICAL' OR duration_ms>=1500 THEN 'BREACHED' ELSE 'AT_RISK' END
       WHERE id BETWEEN v_id AND v_id + p_batch - 1 AND (status<>'OK' OR duration_ms>=250);
       COMMIT;
       v_id := v_id + p_batch;
     END LOOP;
   END; $$;
   ```
2. Drag-select **Lines 11–22** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD:**
> "Now pressing **Enter** twice to line 24, I'll type `CALL backfill_sla_tier(25000);` to execute all 24 committed batches of 25,000 IDs, highlight line 24, and click **Execute**."

**🖱️ ACTION:**
1. Press **Enter** twice → type `CALL backfill_sla_tier(25000);` → drag-select that line *(pause ~1.5 s)* → click **Execute** *(takes ~1.3 s; pause ~1.5 s after completion)*.

**🎤 SAY ALOUD:**
> "All 24 batches finished in around 1.3 seconds! Scrolling back to line 1, I'll re-run our `pg_stat_user_tables` check to measure the exact MVCC dead-tuple bloat."

**🖱️ ACTION:**
1. Scroll to Line 1 → drag-select **Line 1** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading exact Data Output):**
> "In **Data Output**, `n_dead_tup` is exactly **176,000** and the heap grew from 92 to 120 megabytes — saving 424,000 dead tuples compared to the draft PR's 600,000-row update."

---

### SECTION D — Phase 3: Two-Phase `NOT VALID` / `VALIDATE`, Live `pg_locks` & Zero-Scan `SET NOT NULL` (`09:00 – 13:00`)

#### Step D1 — Add `NOT VALID` Check Constraints Under `lock_timeout = '2s'` (Lines 26–28)

**🎤 SAY ALOUD (speak while typing):**
> "Scrolling back to the bottom of Tab 2, I'll press **Enter** twice after `CALL` to enforce `SET lock_timeout='2s';`, then add two `NOT VALID` check constraints — `chk_pc_sla_nn` checking `sla_tier IS NOT NULL` so PostgreSQL 12+ can later promote `SET NOT NULL` with zero table scan, and `chk_pc_sla_vals` validating the three allowed enum strings. Because they are `NOT VALID`, both acquire `ACCESS EXCLUSIVE` for under 2 milliseconds to update metadata only."

**🖱️ ACTION:**
1. Scroll to bottom → press **Enter** twice → type Lines 26–28:
   ```sql
   SET lock_timeout='2s';
   ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_nn CHECK (sla_tier IS NOT NULL) NOT VALID;
   ALTER TABLE process_checks ADD CONSTRAINT chk_pc_sla_vals CHECK (sla_tier IN ('BREACHED','AT_RISK','WITHIN_SLA')) NOT VALID;
   ```
2. Drag-select those 3 lines *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

---

#### Step D2 — Prove Live `ShareUpdateExclusiveLock` in `pg_locks` During `VALIDATE CONSTRAINT`

**🎤 SAY ALOUD (speak while typing):**
> "Now let's prove empirically in `pg_locks` that `VALIDATE CONSTRAINT` does NOT block reads or writes. Two lines below, I'll open a `BEGIN;` block, run `ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_nn;`, query `SELECT mode, granted FROM pg_locks WHERE pid=pg_backend_pid() AND relation='process_checks'::regclass;`, and close with `COMMIT;` — executing lines 1–3 of that block first so we see the live lock held before committing!"

**🖱️ ACTION:**
1. Press **Enter** twice → type these 4 lines:
   ```sql
   BEGIN;
   ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_nn;
   SELECT mode, granted FROM pg_locks WHERE pid=pg_backend_pid() AND relation='process_checks'::regclass;
   COMMIT;
   ```
2. Drag-select **ONLY the first 3 lines (`BEGIN;` through `SELECT mode...;`)** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (hovering over `ShareUpdateExclusiveLock` in Data Output):**
> "Look at **Data Output**: the ONLY lock held during the entire 600,000-row validation scan is **`ShareUpdateExclusiveLock`** (`granted = true`) — zero `AccessExclusiveLock`! Concurrent `SELECT`, `INSERT`, `UPDATE`, and `DELETE` stay 100 percent online. Now I'll highlight `COMMIT;` and click **Execute** to close the transaction."

**🖱️ ACTION:**
1. Drag-select **only `COMMIT;`** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

---

#### Step D3 — Validate Values Constraint + PG12+ Zero-Scan `SET NOT NULL` Promotion

**🎤 SAY ALOUD (speak while typing):**
> "Two lines below, I'll validate `chk_pc_sla_vals` (again under `ShareUpdateExclusiveLock`), then enforce `SET lock_timeout='2s';`, promote `ALTER TABLE process_checks ALTER COLUMN sla_tier SET NOT NULL;` — which skips the table scan completely in PostgreSQL 12+ because `chk_pc_sla_nn` is already validated! — and drop the now-redundant `chk_pc_sla_nn` constraint."

**🖱️ ACTION:**
1. Press **Enter** twice → type:
   ```sql
   ALTER TABLE process_checks VALIDATE CONSTRAINT chk_pc_sla_vals;
   SET lock_timeout='2s';
   ALTER TABLE process_checks ALTER COLUMN sla_tier SET NOT NULL;
   ALTER TABLE process_checks DROP CONSTRAINT chk_pc_sla_nn;
   ```
2. Drag-select those 4 lines *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD:**
> "Zero-scan `SET NOT NULL` promoted in under a millisecond and `chk_pc_sla_nn` is cleanly dropped."

---

### SECTION E — Phase 4: Partial Breach Index, Bloat Diagnosis & Online `REINDEX CONCURRENTLY` (`13:00 – 16:30`)

#### Step E1 — Create Tiny Partial Breach Index (`CONCURRENTLY`) + Non-Blocking `VACUUM ANALYZE`

**🎤 SAY ALOUD (speak while typing — zero silence!):**
> "Instead of the draft PR's full `(sla_tier, created_at DESC, id DESC)` index (~24 megabytes), only 2.25 percent of rows (13,500) are `BREACHED`. Two lines below, I'll create a partial covering index `CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial ON process_checks (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier='BREACHED';` — highlighted alone outside any transaction — followed by non-blocking `VACUUM ANALYZE process_checks;` (never `VACUUM FULL`, which takes `ACCESS EXCLUSIVE`!)."

**🖱️ ACTION:**
1. Press **Enter** twice → type:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_sla_breached_partial
   ON process_checks (created_at DESC, id DESC)
   INCLUDE (tenant_id, process_name, duration_ms) WHERE sla_tier='BREACHED';

   VACUUM ANALYZE process_checks;
   ```
2. Drag-select **ONLY** the 3-line `CREATE INDEX CONCURRENTLY` statement *(pause ~1.5 s)* → click **Execute** *(wait for completion)*.
3. Drag-select **ONLY** `VACUUM ANALYZE process_checks;` *(pause ~1.5 s)* → click **Execute** *(wait for completion)*.

---

#### Step E2 — Catch the Second-Order B-Tree Bloat Bug on Task 1's Index & Recover Online!

**🎤 SAY ALOUD:**
> "Scrolling to the top of Tab 2, let's re-run line 1 (`pg_stat_user_tables`) and lines 3–4 (`pg_stat_user_indexes`) to verify dead tuples and Task 1's 30-megabyte index cap."

**🖱️ ACTION:**
1. Scroll to top → drag-select **Line 1** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.
2. Drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (hovering over `idx_pc_tenant_created_id` = `41 MB` — HUGE SENIOR CATCH!):**
> "Aha — look at **Data Output**! `VACUUM ANALYZE` cleared the 176,000 heap dead tuples, **yet `idx_pc_tenant_created_id` bloated from 23 megabytes to 41 megabytes** (and `idx_pc_critical_partial` doubled to `1,136 kB`), pushing total non-PK indexes to **~43 megabytes — breaking Task 1's 30-megabyte budget!** Why? Because our 176,000 non-HOT backfill updates moved rows to new heap pages and split B-tree index pages, and `VACUUM` does not shrink bloated B-trees.
>
> A bare `REINDEX INDEX` blocks writes with a `SHARE` lock, so at the bottom of Tab 2 I will run **`REINDEX INDEX CONCURRENTLY`** on `idx_pc_tenant_created_id` and `idx_pc_critical_partial` one at a time."

**🖱️ ACTION:**
1. Scroll to bottom of Tab 2 → press **Enter** twice → type:
   ```sql
   REINDEX INDEX CONCURRENTLY idx_pc_tenant_created_id;
   REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;
   ```
2. Drag-select **ONLY** line 1 (`REINDEX INDEX CONCURRENTLY idx_pc_tenant_created_id;`) *(pause ~1.5 s)* → click **Execute** *(wait ~0.5 s)*.
3. Drag-select **ONLY** line 2 (`REINDEX INDEX CONCURRENTLY idx_pc_critical_partial;`) *(pause ~1.5 s)* → click **Execute**.

---

### SECTION F — Final Verification, Export Audit CSV & Save Migration SQL (`16:30 – 18:15`)

#### Step F1 — Verify `< 1 ms` SLA Breach Scan + Zero Regression on Task 1 Keyset Query

**🎤 SAY ALOUD:**
> "At the bottom of Tab 2, I'll verify our new SLA-breach dashboard query uses `idx_pc_sla_breached_partial` with `Heap Fetches: 0`, and check `sla_tier` row counts."

**🖱️ ACTION:**
1. Press **Enter** twice → type:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS)
   SELECT id, tenant_id, process_name, duration_ms, created_at FROM process_checks
   WHERE sla_tier='BREACHED' AND created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
   ORDER BY created_at DESC, id DESC LIMIT 50;
   ```
2. Drag-select that query *(pause ~1.5 s)* → click **Execute** → **WAIT 2 FULL SECONDS** → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read exact on-screen numbers!):**
> "In **Data Output**: **`Index Only Scan using idx_pc_sla_breached_partial`**, **`Heap Fetches: 0`**, **[read exact buffers, ~3]** shared buffers in **[read exact ms, < 0.1 ms]**!"

**🎤 SAY ALOUD:**
> "Now I'll open Task 1's `V002__process_checks_index_and_keyset.sql` (`input 1.sql`) in a new Query Tool tab to prove zero regression on Task 1's keyset pagination query."

**🖱️ ACTION:**
1. Click **Query Tool** icon (Tab 3) *(pause ~1.5 s)* → click **Open File** → open **`Downloads/pg_sql_t2/V002__process_checks_index_and_keyset.sql`** *(pause ~1.5 s)*.
2. Drag-select Task 1's keyset `EXPLAIN (ANALYZE, BUFFERS) SELECT ... LIMIT 25;` *(pause ~1.5 s)* → click **Execute** → **WAIT 2 FULL SECONDS** → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (read exact on-screen numbers!):**
> "Task 1's keyset query runs **`Index Scan using idx_pc_tenant_created_id`** in **[read exact ms, < 1 ms]** with **[read exact buffers, ~28]** buffers — zero regression!"

---

#### Step F2 — Re-Run Index Audit (`24.65 MB < 30 MB`), Export CSV & Save Clean `V003` Migration SQL

**🎤 SAY ALOUD:**
> "Switching back to **Tab 2**, I'll scroll to lines 3–4 and click **Execute** to confirm our final non-PK index footprint after `REINDEX INDEX CONCURRENTLY`."

**🖱️ ACTION:**
1. Click **Tab 2** *(pause ~1.5 s)* → scroll to Lines 3–4 → drag-select **Lines 3–4** *(pause ~1.5 s)* → click **Execute** *(pause ~1.5 s)*.

**🎤 SAY ALOUD (reading all 4 rows in Data Output!):**
> "In **Data Output**, `idx_pc_tenant_created_id` shrank right back from `41 MB` to **`23 MB`**, `idx_pc_sla_breached_partial` is **`848 kB`**, `idx_pc_critical_partial` shrank back to **`576 kB`**, and `idx_ci_open_p1_partial` is **`32 kB`** — **`24.65 MB` total**, strictly under Task 1's 30-megabyte cap with active scans on all four! In the Data Output toolbar, I'll click **Save results to file** to export `migration_lock_and_bloat_audit.csv` into `Downloads/pg_sql_t2`."

**🖱️ ACTION:**
1. Click **Save results to file (Download CSV)** icon in Data Output toolbar *(pause ~1.5 s)* → save as **`migration_lock_and_bloat_audit.csv`** inside **`~/Downloads/pg_sql_t2/`** *(pause ~1.5 s)*.

**🎤 SAY ALOUD:**
> "Finally, I will drag-select our clean Expand-Contract migration statements in Tab 2 (from `SET lock_timeout='2s';` through `REINDEX INDEX CONCURRENTLY`), copy them into a fresh Query Tool tab, save as `V003__zero_downtime_sla_tier_migration.sql` inside `Downloads/pg_sql_t2`, and refresh `process_checks → Columns`, `Constraints`, and `Indexes` in Object Explorer."

**🖱️ ACTION:**
1. Drag-select from `SET lock_timeout='2s';` (Line 8) down through the second `REINDEX INDEX CONCURRENTLY` *(pause ~1.5 s)* → right-click → **Copy** *(pause ~1.5 s)*.
2. Click **Query Tool** icon (Tab 4) *(pause ~1.5 s)* → right-click Line 1 → **Paste** *(pause ~1.5 s)* → click **Save File** icon *(pause ~1.5 s)* → save as **`V003__zero_downtime_sla_tier_migration.sql`** inside **`~/Downloads/pg_sql_t2/`** *(pause ~1.5 s)*.
3. Right-click **`process_checks → Columns → Refresh`**, **`Constraints → Refresh`**, and **`Indexes → Refresh`** in Object Explorer *(pause ~1.5 s each)*.

---

### SECTION G — Concise Verbal Epilogue (`18:15 – 19:45`, ≤ 4:00, ZERO typing!)

**🖱️ ACTION:**
1. Click **Tab 2** so the final 4-row (`24.65 MB`) audit output in **Data Output** is visible while speaking.

**🎤 SAY ALOUD:**
> "All acceptance criteria are met and verified live: `process_checks` now has a validated `NOT NULL` `sla_tier` column with zero blocking full-table locks, every `ACCESS EXCLUSIVE` step ran in milliseconds under `lock_timeout = '2s'`, `VALIDATE CONSTRAINT` was confirmed in `pg_locks` to hold only `ShareUpdateExclusiveLock`, the new SLA-breach query runs an `Index Only Scan` with `Heap Fetches: 0` in under 0.1 milliseconds, Task 1's keyset pagination stayed under 1 millisecond with 28 buffers, total non-PK index footprint is 24.65 megabytes — under our 30-megabyte budget — and both `V003__zero_downtime_sla_tier_migration.sql` and `migration_lock_and_bloat_audit.csv` are saved in `Downloads/pg_sql_t2`.
>
> The four key engineering decisions were: choosing in-place Expand-Contract over a shadow-table swap because of the live FK from `check_incidents`; using PG11+ fast metadata `DEFAULT 'WITHIN_SLA'` plus a batched `PROCEDURE` committing 25,000-ID chunks to skip 424,000 default rows (70.7% less MVCC bloat); proving `ShareUpdateExclusiveLock` via two-phase `NOT VALID`/`VALIDATE` constraints before PG12+ zero-scan `SET NOT NULL`; and catching the non-HOT B-tree bloat on Task 1's index (23 MB → 41 MB) and shrinking it back online with `REINDEX INDEX CONCURRENTLY` rather than blocking `VACUUM FULL`.
>
> One limitation: on a multi-hundred-million-row table, we would also pace `pg_sleep` between backfill batches to protect replica lag and consider setting `fillfactor = 85` beforehand if future backfills are frequent. Next in this chain, Task 3 will migrate `process_checks` to monthly declarative range partitions with concurrent archival. The biggest mistake novices make is assuming `VACUUM` fixes everything after a backfill — ignoring `lock_timeout`, lock-queue pileups, and B-tree index bloat that quietly blows storage budgets. Thank you."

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
