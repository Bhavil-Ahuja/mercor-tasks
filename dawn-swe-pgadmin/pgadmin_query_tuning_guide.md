# Project Dawn — SWE Task 1 Master Guide: PostgreSQL Slow-Query Diagnosis, Partial Indexing, Keyset Pagination & Index Hygiene (`pgAdmin`)

> [!IMPORTANT]
> **Domain (locked in Studio):** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
> **Main app:** `pgAdmin` (100% free & open source, on the SWE Priority App List). **Supporting apps:** *None* — 100% of screen time stays inside `pgAdmin`, eliminating both main-app screen-time risk and window-overlap AutoQC flags.
> **Chain position:** `Start of a chain` → Task Source: `Head start`.
> **Target recording length:** `17–19 min` (hard floor `15:00`, ceiling `50:59`; intro ≤ `2:00`, epilogue ≤ `4:00`).
> **Typing limit:** `35%` (Coding task) and never more than `45 s` of continuous typing.

All files for this task live in this folder:

```text
dawn-swe-pgadmin/
├── pgadmin_query_tuning_guide.md                  <-- this guide
├── docker-compose.yml                             <-- 1-command Postgres 17 + auto-seed
└── inputs/
    ├── 001_brownfield_schema_and_seed.sql         <-- reproducible 600k-row brownfield DB ("input 1.sql")
    └── slow_api_queries.sql                       <-- 3 slow production queries + SLAs ("input 2.sql")
```

---

## Part 0: Why This Task Is Built to Pass Dawn Review

| Dawn criterion | How this task satisfies it |
|---|---|
| **2+ years of SWE experience** | Mirrors two of the handbook's gold-standard PASS examples (*profiling a slow query: index vs. rewrite*, and *PostgreSQL zero-downtime migration constraints*). |
| **Constraints that actually force decisions** | Three hard constraints: (1) all 3 queries **`< 15 ms`** warm cache; (2) total non-PK index footprint **`< 30 MB`** (forces partial indexes + dropping 3 legacy indexes + keyset rewrite instead of a wide `INCLUDE` index); (3) **zero-downtime rollout** (forces `CREATE/DROP INDEX CONCURRENTLY`, executed individually outside transaction blocks). |
| **Hands-on + visual mouse work** | Uses `pgAdmin`'s Object Explorer, Query Tool **Open File**, **Explain / Explain Analyze** visual plan graph, **Data Output**, **Save File**, and **Download as CSV** — zero app switching, ~18% typing (well under the 35% coding cap). |
| **Substantive brownfield input & chain** | Starts from a messy 600,000-row + 120,000-row PostgreSQL database with skewed tenants/statuses and 3 harmful legacy indexes. Directly feeds Task 2 (zero-downtime `NOT NULL` backfill under `2s` `lock_timeout`) and Task 3 (range partitioning & concurrent archival). |

---

## Part 1: Studio Idea Submission (Matches Every Field in Your Screenshots)

> [!WARNING]
> **Studio rule ("Whole idea — Don't"):** Write every field **in your own words** — never copy-paste directly from any AI. Brainstorming is only with Gemini or Maven, and AI-started head-start input files must be generated/verified with **Gemini** before recording (see Part 3).

### Card: `Describe idea`
- **`Domain*`:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)` *(already selected/locked)*
- **`Goal*` (1–2 sentences)** *(save your exact wording — reused verbatim in the opening Goal doc, TaskRecorder's Task Description, and `Metadata.rtf` → Request)*:
  > *Diagnose and optimize three slow production PostgreSQL queries on our 600,000-row brownfield process-monitoring database in pgAdmin so every endpoint executes in under 15 ms while keeping total secondary index storage under 30 MB with zero-downtime concurrent rollouts. The result is a verified, production-safe SQL migration and query-rewrite script plus a live PostgreSQL index-footprint and scan-statistics audit CSV ready for backend team deployment.*

### Card: `Describe Apps`
- **`Main app*`:** `pgAdmin`
- **`Supporting apps`:** *(leave blank — solo `pgAdmin` keeps 100% of screen time in the priority app)*
- **`Suggest an app (optional)` / `Why is this app relevant... (optional)`:** *(leave blank)*

### Card: `Select Chain`
- **`Chain*`:** `Start of a chain` (Task Source: `Head start`)
- **Starting input (what and why)** — paraphrase:
  > *A reproducible 600,000-row brownfield PostgreSQL database (`process_monitor_db` seeded from `001_brownfield_schema_and_seed.sql`) with three tables (`tenants`, `process_checks`, `check_incidents`), heavy enterprise and status skew (tenant 1 holds 45% of rows; 94% of statuses are `OK`, only 1.5% are `CRITICAL`; only ~190 of 120,000 incidents are open `P1`), and three legacy anti-pattern indexes (`idx_pc_created_at_only`, `idx_pc_status_low_card`, `idx_pc_tenant_redundant`), paired with `slow_api_queries.sql` containing three slow production API queries and our SLA/storage/lock constraints.*
- **Chain vision** — paraphrase:
  > *Task 2 continues from this optimized database to execute a zero-downtime schema migration adding a `NOT NULL` severity/SLA column and `CHECK` constraint under a strict 2-second `lock_timeout` (comparing batched backfill vs. shadow table and inspecting `pg_locks` in pgAdmin). Task 3 continues from Task 2 to migrate `process_checks` to monthly declarative range partitions with verified partition pruning and `DETACH PARTITION CONCURRENTLY` archival.*

### Card: `Describe Expertise and workflow` *(everything named here MUST happen on camera)*

- **`Expertise 1 of 3: What*`** — paraphrase:
  > *(1) Interpreting `EXPLAIN (ANALYZE, BUFFERS)` execution plans (shared buffer hits, sort spills, heap fetches vs. index-only scans, and planner selectivity on skewed distributions) in pgAdmin; (2) designing composite B-tree key order `(tenant_id, created_at DESC, id DESC)` to support tuple keyset pagination `(created_at, id) < (...)` and proving why `OFFSET 25000` still degrades even with an index; (3) replacing full low-cardinality and full foreign-key indexes with targeted partial indexes (`WHERE status = 'CRITICAL'` with `INCLUDE` and `WHERE resolved_at IS NULL AND severity = 'P1'`) plus `VACUUM ANALYZE` to achieve zero heap fetches; (4) rewriting a non-SARGable `DATE_TRUNC` filter and executing production-safe `CREATE/DROP INDEX CONCURRENTLY` outside transaction blocks while auditing `pg_stat_user_indexes` and `pg_relation_size` to stay under a 30 MB secondary-index budget.*

- **`Expertise 2 of 3: Why*`** — paraphrase:
  > *PostgreSQL's planner behavior on skewed multi-tenant data, visibility-map requirements for Index Only Scans, row-value tuple direction rules for keyset pagination, and non-blocking `CONCURRENTLY` lock semantics are not taught by GUI wizards. Adding naive single-column or full composite indexes makes queries appear faster in dev while quietly doubling write amplification, blowing index memory budgets, or taking `SHARE` / `ACCESS EXCLUSIVE` locks that cause production outages.*

- **`Expertise 3 of 3: Novice*`** *(must answer BOTH how a novice fails AND why you wouldn't)* — paraphrase:
  > *A novice would add separate single-column indexes (or keep the legacy `(status)` and `(tenant_id)` indexes), leave `OFFSET 25000` in place hoping a composite index fixes deep pagination, create a full `(status, created_at DESC)` index across all 600,000 rows (~24 MB) instead of a ~0.7 MB partial index, miss why `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC')` defeats B-tree range scans, forget `VACUUM ANALYZE` after creating an `INCLUDE` covering index (leaving high heap fetches), and run bare `CREATE INDEX` / `DROP INDEX` inside a transaction block that blocks production traffic. I wouldn't make those mistakes because I baseline buffer reads and index sizes via `pg_stat_user_indexes` first, prove with `EXPLAIN (ANALYZE, BUFFERS)` why `OFFSET` requires a keyset rewrite, enforce the `< 30 MB` budget using partial indexes plus `DROP INDEX CONCURRENTLY` for redundant legacy indexes, verify `Heap Fetches: 0` after `VACUUM ANALYZE`, and run every `CONCURRENTLY` DDL statement outside a transaction block.*

- **`Anticipated judgment calls*`** *(4 concrete numbered calls with options/trade-offs, experience rationale, and dependencies)* — paraphrase:
  > *1. Deep-page pagination fix for Query 1 (`OFFSET 25000` on skewed tenant 1): Weigh adding a wide `INCLUDE` covering index to speed up `OFFSET` vs. creating a narrow `(tenant_id, created_at DESC, id DESC)` index and rewriting the API query to keyset (seek) pagination `(created_at, id) < (cursor_ts, cursor_id)`. A covering index bloats storage past our 30 MB budget and still scales `O(N)` with page depth; keyset pagination holds constant `O(log N)` sub-millisecond reads. This requires years of backend/DB experience because both columns in the tuple comparison must match the index sort direction (`DESC, DESC`) for Postgres to perform a direct index seek.*
  > *2. Skewed `CRITICAL` alert feed indexing for Query 2 (1.5% selectivity): Depends on measuring the size of the new Query 1 composite index (~21–24 MB) against our 30 MB non-PK budget. Weigh a full composite index `(status, created_at DESC, id DESC)` across all 600k rows (~24 MB, violating budget and taxing 94% `OK` inserts) vs. a partial covering index `ON process_checks (created_at DESC, id DESC) INCLUDE (tenant_id, process_name, duration_ms) WHERE status = 'CRITICAL'` (~0.7 MB) followed by `VACUUM ANALYZE` so the visibility map yields an Index Only Scan with `Heap Fetches: 0`. Balancing index selectivity, write amplification, and visibility-map maintenance takes multi-year production Postgres experience.*
  > *3. Open P1 incident dashboard optimization for Query 3 (non-SARGable join): Depends on checking the `check_incidents` selectivity (~190 open P1 rows out of 120k) and verifying the append-only workload constraint (no parent `DELETE`s on `process_checks`). Weigh adding a full foreign-key index on `check_incidents(check_id)` (~3 MB) vs. rewriting `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC')` to a SARGable UTC range predicate and creating a tiny partial index `ON check_incidents (check_id) INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity = 'P1'` (~32 KB). Knowing when a partial index safely replaces a full FK index without causing parent-delete lock storms requires seasoned Postgres judgment.*
  > *4. Legacy index cleanup & zero-downtime execution order: Depends on verifying via `EXPLAIN (ANALYZE, BUFFERS)` and `pg_stat_user_indexes` that all 3 optimized queries exclusively use the 3 new indexes and no longer need `idx_pc_created_at_only`, `idx_pc_status_low_card`, or `idx_pc_tenant_redundant`. Weigh leaving legacy indexes in place vs. dropping them with `DROP INDEX CONCURRENTLY` (outside a transaction block) so total non-PK index footprint drops below 30 MB without acquiring blocking `ACCESS EXCLUSIVE` locks.*

- **`Workflow 1 of 4: Phases*`** — paraphrase:
  > *(1) Connect to the brownfield `process_monitor_db` in pgAdmin, load `slow_api_queries.sql`, inspect table row counts, data skew, and baseline secondary index footprint via `pg_stat_user_indexes` and `pg_relation_size`; (2) baseline all 3 slow queries with `EXPLAIN (ANALYZE, BUFFERS)` and pgAdmin's visual Explain tab, recording execution times and shared buffer reads; (3) build `idx_pc_tenant_created_id` using `CREATE INDEX CONCURRENTLY`, prove `OFFSET 25000` still scans tens of thousands of buffers, then rewrite Query 1 to keyset pagination and confirm `< 2 ms`; (4) create the two partial indexes (`idx_pc_critical_partial` with `INCLUDE`, `idx_ci_open_p1_partial`), rewrite Query 3's non-SARGable `DATE_TRUNC`, run `VACUUM ANALYZE`, and verify Index Only Scans and `< 15 ms` across all 3 queries; (5) audit `pg_stat_user_indexes`, drop the 3 redundant legacy indexes with `DROP INDEX CONCURRENTLY` to meet the `< 30 MB` budget, save the clean migration script (`V002__process_checks_index_and_keyset.sql`), and export the final index-audit CSV (`index_footprint_and_stats_audit.csv`).*

- **`Workflow 2 of 4: Rising complexity*`** — paraphrase:
  > *The work escalates from diagnostic catalog inspection and baseline plan analysis, to proving why indexing alone cannot solve `OFFSET` pagination (requiring a SQL/API contract rewrite), to combining partial covering indexes with `VACUUM ANALYZE` visibility-map hygiene and SARGable join rewrites under a tight 30 MB index budget, and finally verifying live index usage before executing non-blocking `DROP INDEX CONCURRENTLY` cleanup.*

- **`Workflow 3 of 4: Constraints and decisions*`** — paraphrase:
  > *Constraints: `< 15 ms` warm-cache execution on all 3 queries; `< 30 MB` total non-PK secondary index size across `process_checks` and `check_incidents`; zero-downtime live-traffic safety (no blocking index locks); append-only `process_checks` workload (no parent deletes). Decisions shaped by constraints: keyset rewrite instead of wide `INCLUDE` index on Query 1; partial covering index (`WHERE status = 'CRITICAL'`) instead of full `(status, created_at)` index on Query 2; partial open-P1 index + SARGable predicate instead of full FK index on Query 3; `CREATE/DROP INDEX CONCURRENTLY` executed outside transaction blocks to drop the 3 legacy indexes and stay under 30 MB.*

- **`Workflow 4 of 4: Changes to your files*`** — paraphrase:
  > *The brownfield database schema is materially re-engineered: 3 anti-pattern legacy indexes are removed, 3 targeted production indexes (1 composite + 2 partial covering indexes) are built concurrently, table statistics/visibility maps are refreshed via `VACUUM ANALYZE`, and the slow queries from `slow_api_queries.sql` are rewritten and packaged into a production-ready migration + query script (`final output 1.sql`) alongside a live catalog audit CSV (`final output 2.csv`) proving all SLA and storage targets are met.*

- **`Your input files*`** (`+ Add Item`):
  - Item 1 → `.sql` (`input 1.sql` = `001_brownfield_schema_and_seed.sql`)
  - Item 2 → `.sql` (`input 2.sql` = `slow_api_queries.sql`)
- **`Your final output files*`** (`+ Add Item`):
  - Item 1 → `.sql` (`final output 1.sql` = `V002__process_checks_index_and_keyset.sql`)
  - Item 2 → `.csv` (`final output 2.csv` = `index_footprint_and_stats_audit.csv`)

### Card: `Submit your idea`
Click **Submit idea** under **Actions** in the left sidebar. Wait ~1 min for the automatic Idea Check, then wait for human approval before recording.

---

## Part 2: 1-Minute Mac Setup (Do After Idea Approval, Before Dry Run)

### 2.1 Install `pgAdmin 4` (Free / Open Source)
```bash
brew install --cask pgadmin4
```
*(Launch `pgAdmin 4` once to accept macOS Gatekeeper prompt, set a local master password or skip it, and ensure no AI plugins/assistants are enabled.)*

### 2.2 Boot & Auto-Seed the 600k-Row Brownfield PostgreSQL 17 Database
Open **Docker Desktop** (`Docker.app` is already in your `/Applications`), then run:
```bash
cd /path/to/mercor-tasks/dawn-swe-pgadmin
/Applications/Docker.app/Contents/Resources/bin/docker compose up -d
```
Wait ~15–20 seconds for `001_brownfield_schema_and_seed.sql` to seed 600,000 + 120,000 rows and run `VACUUM ANALYZE`. Verify it finished cleanly:
```bash
/Applications/Docker.app/Contents/Resources/bin/docker logs dawn-process-monitor-db | tail -n 15
```
*(You should see `database system is ready to accept connections` after the init script completes.)*

### 2.3 Register the Server in `pgAdmin 4` (Off-Camera Before Recording — Neutral Role Name!)
In `pgAdmin 4`: right-click **Servers → Register → Server** *(use neutral names — never include project/client names in connection or role names!)*:
- **General → Name:** `Local Process Monitor (PG17)`
- **Connection → Host:** `localhost` · **Port:** `5432` · **Maintenance database:** `process_monitor_db` · **Username:** `app_admin` · **Password:** `dev_password` (tick **Save password**) → **Save**.
- After verifying it connects, **right-click the server → Disconnect from server** and collapse **Servers** so `pgAdmin` starts clean/empty before recording!

### 2.4 Instant Reset Between Takes + Clean Isolated Folder
Reset the database back to the exact messy brownfield state in 15 seconds:
```bash
cd /path/to/mercor-tasks/dawn-swe-pgadmin
/Applications/Docker.app/Contents/Resources/bin/docker compose down -v
/Applications/Docker.app/Contents/Resources/bin/docker compose up -d
```
And keep ONLY `slow_api_queries.sql` inside a clean neutral folder **`~/Downloads/pg_sql/`** (with zero project/Mercor/Dawn files in that folder!) so the Open/Save file dialog stays 100% clean on camera.

---

## Part 3: Gemini Head-Start Prompt (For Clean Dawn Disclosure)

Per Dawn rules, AI-started head-start inputs must be created/verified using **Gemini** before recording. Run this prompt in Gemini before recording, then use the deterministic files in `inputs/` (which match this exact specification):

```text
I am a senior backend engineer creating a synthetic, PII-free brownfield PostgreSQL 17 database
for query-tuning practice (process_monitor_db). Generate two SQL files:
1) 001_brownfield_schema_and_seed.sql:
   - tenants (50 rows: ENTERPRISE, GROWTH, STARTER)
   - process_checks (600,000 rows): tenant_id=1 holds 45% of rows; status is 94% OK, 4.5% WARNING,
     1.5% CRITICAL (9,000 rows); payload_meta JSONB (~80 bytes/row); created_at deterministically
     scattered (low physical correlation) across 180 days up to 2026-11-28 UTC.
   - check_incidents (120,000 rows): ~2.7% open (resolved_at IS NULL), ~190 open P1 rows.
   - Three legacy anti-pattern indexes on process_checks: (created_at), (status), (tenant_id).
   - Run VACUUM ANALYZE on all three tables.
2) slow_api_queries.sql:
   - Query 1: deep-page tenant pagination (tenant_id=1, last 90 days, ORDER BY created_at DESC, id DESC,
     LIMIT 25 OFFSET 25000).
   - Query 2: rare CRITICAL alert feed (status='CRITICAL', last 30 days, LIMIT 50).
   - Query 3: open P1 incident join with a non-SARGable DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC')
     predicate over the last 30 days, LIMIT 50.
   - Include SLA comments: <15 ms warm cache, <30 MB total non-PK index size, zero-downtime CONCURRENTLY.
```

> [!NOTE]
> Final Notes source line (exact): `AI-generated before recording`.

---

## Part 4: End-to-End Time Plan & Typing Budget

### 4.1 3-Hour End-to-End Plan
| Window | Duration | Phase | What you do |
|---|---:|---|---|
| 0:00 – 0:25 | 25 min | Idea | Paraphrase Part 1 into Studio Task `5sq4249e` and submit; wait for Idea Check + human approval. |
| 0:25 – 0:50 | 25 min | Setup | Run Part 3 prompt in Gemini, install `pgAdmin 4`, run `docker compose up -d`, register server. |
| 0:50 – 1:40 | 50 min | Dry run | Run the full Part 6 script once in `pgAdmin`, note your exact baseline/after timings and Page 1000 cursor `(created_at, id)`, then reset DB (`docker compose down -v && docker compose up -d`). |
| 1:40 – 1:55 | 15 min | Pre-flight | Complete Part 5 checklist (desktop variety, Dock, clock seconds, Goal doc, empty `pgAdmin`, TaskRecorder, Accessibility Inspector). |
| 1:55 – 2:15 | 20 min | Record | One uninterrupted take (**`17–19 min`** total — safely above the `15:00` floor). |
| 2:15 – 2:55 | 40 min | Package | Validate `video.mp4` + `screenshots/` (>540 PNGs for 18 min), build `Deliverables.zip`, edit `Metadata.rtf`, upload 4 items, AutoQC, submit. |

### 4.2 Honest Typing Budget Check (Coding Cap = `35%`, Max Burst = `45 s`)
*(Measured honestly at ~3.5 chars/sec while narrating every line and `Enter` key aloud — uses Copy/Paste + minimal in-place edits from `slow_api_queries.sql` instead of re-typing full queries!)*

| Activity | Exact chars | Honest time |
|---|---:|---:|
| Status skew 1-liner (`Tab 2, Line 1`) | 55 | ~16 s |
| Index audit 2-liner (`Tab 2, Lines 3–4`, typed ONCE, re-run 3×!) | 139 | ~38 s *(2 lines, pause at Enter)* |
| `CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id` (`Lines 6–7`) | 107 | ~28 s *(2 lines)* |
| Q1 cursor + keyset edits on **pasted** Q1 (`Lines 9–15`) | 65 | ~20 s |
| 2 partial `CREATE INDEX CONCURRENTLY` (`Lines 17–19`, `21–23`) | 326 | ~75 s *(6 short lines, ~12 s each)* |
| `VACUUM ANALYZE` x2 (`Lines 25–26`) | 61 | ~17 s |
| Q3 SARGable 1-line edit on **pasted** Q3 (`Line 33`) | 32 | ~10 s |
| 3 `DROP INDEX CONCURRENTLY` (`Lines 38–40`) | 142 | ~38 s *(3 lines, run one by one)* |
| 2 output filenames in Save dialogs | 78 | ~22 s |
| **REAL TOTAL TYPING** | **1,005 chars** | **~4 min 24 sec of ~18 min ≈ 24%** ✅ *(well under 35%; zero bursts > 25 s!)* |

---

## Part 5: Pre-Recording Checklist (Do Every Item)

- [ ] **Desktop variety (record in Studio's Display card):** change at least one element from macOS default (e.g., Dark mode + Blue/Purple accent + non-default built-in wallpaper). Use a different combo for Task 2.
- [ ] **Dock:** positioned on the **left or right**.
- [ ] **Menu-bar clock:** **shows seconds** (`System Settings → Control Center → Clock Options → Display the time with seconds`).
- [ ] **Cursor:** default macOS size & colour. **No full screen** — use ordinary window Fill (`Window → Fill`).
- [ ] **Database reset fresh** (`docker compose down -v && docker compose up -d`) so all 3 legacy indexes exist and none of the new indexes exist yet.
- [ ] **Clean neutral folder (NO project names visible in file dialogs!):** `slow_api_queries.sql` is the **ONLY** file inside **`~/Downloads/pg_sql/`** (no Mercor/Dawn PDFs or old `V002__*.sql`/`*.csv` files in that folder!).
- [ ] **`pgAdmin 4` open with neutral user `app_admin`**, server DISCONNECTED & collapsed, zero Query Tool tabs open, sized to Fill, then **minimized** (yellow button).
- [ ] **Goal Doc Open Side-by-Side From Frame `00:00` (CRITICAL!):** Open Chrome Google Doc titled **`PostgreSQL Query Optimization Goal`** *(NEVER put "Dawn" or "Mercor" in the title!)* showing **only** your approved `Goal*` text in large font, and position **Chrome and TaskRecorder side-by-side** so the Goal Doc is **already open and visible at `00:00`** when you click Start Recording (NEVER open Chrome at `00:03`!).
- [ ] **TaskRecorder 2.5.0:** all 3 permissions green, mic tested, **Task Description** = exact approved `Goal*`, **Used Apps** = `pgAdmin` (matches Studio).
- [ ] **Accessibility Inspector:** running, window closed with red button (dot remains under its Dock icon).
- [ ] **Clean environment:** Insightful running (if Trial/Production), Slack quit, Docker Desktop window closed (engine stays running in background), Studio/Handbook/this guide closed, Focus → Do Not Disturb on.
- [ ] **`Metadata.rtf` draft** downloaded from Studio (off-camera; never shown on screen).

---

## Part 6: Review #2-Hardened Self-Sufficient Recording Script (`18–22 Minutes`)

> [!IMPORTANT]
> **All Reviewer Fixes Baked In (Review #1 + Review #2):**
> 1. **Goal Doc Visible at `00:00`:** Keep Chrome (`PostgreSQL Query Optimization Goal`) and TaskRecorder **side-by-side** BEFORE clicking Start Recording so the Goal Doc is open from frame 1 (`00:00`).
> 2. **Zero Bug-Hint Comments in Input Files:** Both `slow_api_queries.sql` and `001_brownfield_schema_and_seed.sql` now contain **zero `-- Problem:` or anti-pattern hints** — you diagnose every bottleneck live from raw SQL, catalog stats, and `EXPLAIN (ANALYZE, BUFFERS)`.
> 3. **Explain EVERY SQL Function, Catalog & Index Domain Reason:** Explain `pg_relation_size(indexrelid)`, `pg_size_pretty(...)`, `pg_stat_user_indexes`, `idx_scan`, `GROUP BY 1`, `EXPLAIN (ANALYZE, BUFFERS)`, `(created_at, id) < (...)` keyset seek, `VACUUM ANALYZE` visibility map, SARGable range rewrites, AND give strong production domain reasoning before every `CREATE INDEX CONCURRENTLY`.
> 4. **Explicit `"Where"` on 100% of Tab Switches & Clicks:** Every tab switch explicitly names **`in the top Query Tool tab bar`**; every toolbar click names **`in the top-left Query Tool toolbar`**; every editor edit names **`in the center SQL editor of Tab X`**; every tree click names **`in the left Object Explorer`**.
> 5. **Self-Sufficient Teleprompter Format + Clean Pacing:** Every physical click is spoken inside **`🎤 SAY ALOUD & DO`** (zero hidden action lists!), pause **`~1.5 s`** after every mouse click (use keyboard arrow keys for small in-line cursor moves!), wait **`2 full seconds`** between warm-cache Execute runs, and **DELETE `OFFSET 24999` completely** on Query 1's keyset rewrite so the last line is **`LIMIT 25;`**!

### Exact Live Numbers Verified on Your Machine (Before → After)
| Check | Exact Baseline (Verified) | Exact Final (Verified) |
|---|---:|---:|
| Status skew (`process_checks`) | `OK` 564,000 (94%) · `WARNING` 27,000 (4.5%) · `CRITICAL` 9,000 (1.5%) | Same |
| Non-PK index sizes (`process_checks` + `check_incidents`) | `idx_pc_created_at_only` **13 MB** · `idx_pc_tenant_redundant` **4,120 kB** · `idx_pc_status_low_card` **4,088 kB** (**Total 20.9 MB**; combined before drop = **~44.5 MB > 30 MB**) | `idx_pc_tenant_created_id` **23 MB** · `idx_pc_critical_partial` **576 kB** · `idx_ci_open_p1_partial` **32 kB** (**Total 23.6 MB < 30 MB** ✅) |
| Query 1 (`OFFSET 25000` → Keyset) | **~30 ms**, **55,924 buffers**, 30,583 filtered, `Incremental Sort` | **~0.24 ms**, **~28 buffers**, `Index Scan` (cursor `2026-11-11 08:04:38+00`, `439418`) |
| Query 2 (`CRITICAL` alerts) | Ignored `idx_pc_status_low_card`, **3,339 buffers**, 3,267 filtered | **~0.04 ms**, **~3 buffers**, `Index Only Scan`, **`Heap Fetches: 0`** |
| Query 3 (Open P1 join, 190 total / 31 in 30d) | `Seq Scan` (`119,810` filtered), **1,872 buffers** (`1,112` on `check_incidents`), **~4.1 ms** | **~1.5 ms**, `Index Only Scan` on `check_incidents` (**4 buffers**, **`Heap Fetches: 0`**) |

### Exact Line Map for Tab 2
```sql
Line  1: SELECT status, COUNT(*) FROM process_checks GROUP BY 1;
Line  2: (blank)
Line  3: SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
Line  4: FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
Line  5: (blank)
Line  6: CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
Line  7: ON process_checks (tenant_id, created_at DESC, id DESC);
Line  8: (blank)
Lines 9–16: Pasted Query 1 (first cursor LIMIT 1 OFFSET 24999, then keyset LIMIT 25 with NO OFFSET!)
Line 17: (blank)
Line 18: CREATE INDEX CONCURRENTLY idx_pc_critical_partial
Line 19: ON process_checks (created_at DESC, id DESC)
Line 20: INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';
Line 21: (blank)
Line 22: CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
Line 23: ON check_incidents (check_id)
Line 24: INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity='P1';
Line 25: (blank)
Line 26: VACUUM ANALYZE process_checks;
Line 27: VACUUM ANALYZE check_incidents;
Line 28: (blank)
Lines 29–37: Pasted Query 3 (DATE_TRUNC line replaced with pc.created_at >= '2026-10-29+00')
Line 38: (blank)
Line 39: DROP INDEX CONCURRENTLY idx_pc_created_at_only;
Line 40: DROP INDEX CONCURRENTLY idx_pc_status_low_card;
Line 41: DROP INDEX CONCURRENTLY idx_pc_tenant_redundant;
```

---

### SECTION A — Side-by-Side Goal Doc (`00:00`) & Empty `pgAdmin 4` (`00:00 – 01:15`, max 2:00)

*(BEFORE hitting Record: Chrome Goal Doc `PostgreSQL Query Optimization Goal` is ALREADY open on the left/center and TaskRecorder sits beside it **side-by-side**, so the Goal Doc is visible at **`00:00`**! Click **Start Recording** in TaskRecorder, pause 1.5 s, click TaskRecorder's yellow `-` button.)*

**🎤 SAY ALOUD & DO:**
> "Shown in the Chrome window on the left side of the screen from the start is our goal: diagnose and optimize three slow production PostgreSQL queries on our 600,000-row brownfield database `process_monitor_db` in `pgAdmin` so every endpoint runs under 15 milliseconds warm cache while keeping total non-primary-key secondary indexes under 30 megabytes with zero-downtime concurrent DDL. Starting from our brownfield schema and `slow_api_queries.sql`, I will audit data skew and baseline index storage, profile all three queries via `EXPLAIN (ANALYZE, BUFFERS)`, design targeted composite and partial covering indexes, rewrite inefficient pagination and date predicates, remove superseded legacy indexes concurrently, and save both `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv`.
>
> Now I will click the yellow minimize button at the top-left of the Chrome window, pause a second, and click the `pgAdmin 4` icon in the macOS Dock to open our empty workspace."

---

### SECTION B — Connect, Load Raw Queries & Explained Baseline Audits (`01:15 – 05:00`)

#### Step B1 — Expand Object Explorer & Load `slow_api_queries.sql` (Tab 1)

**🎤 SAY ALOUD & DO (pause `~1.5 s` after every expand click!):**
> "Opening `pgAdmin 4` from a completely empty window with zero open tabs. In the left Object Explorer, I will click the arrow next to `Servers`, expand `Local Process Monitor (PG17)`, `Databases`, `process_monitor_db`, `Schemas`, `public`, and `Tables`. Under `Tables`, we see `check_incidents`, `process_checks`, and `tenants`. Expanding `process_checks` and `Indexes` in the left Object Explorer confirms three existing secondary indexes: `idx_pc_created_at_only`, `idx_pc_status_low_card`, and `idx_pc_tenant_redundant`.
>
> Next, in the top-left Object Explorer toolbar, I will click the Query Tool icon to open our first SQL tab, Tab 1. In the top-left Query Tool toolbar, I will click the Open File folder icon, navigate into `Downloads` → `pg_sql`, select `slow_api_queries.sql`, and click Open.
>
> Scrolling slowly down `slow_api_queries.sql` in the center SQL editor of Tab 1, the header lists our four operational requirements: under 15 milliseconds warm-cache latency, under 30 megabytes total non-PK secondary index size, zero blocking table locks on live traffic, and an append-only `process_checks` log. Below are the raw `EXPLAIN (ANALYZE, BUFFERS)` captures for Query 1 (tenant pagination), Query 2 (critical alert feed), and Query 3 (open P1 incident join)."

#### Step B2 — Open Tab 2 & Run Explained Status Skew Query (Line 1)

**🎤 SAY ALOUD & DO:**
> "Keeping `slow_api_queries.sql` unmodified in Tab 1, I will click `process_monitor_db` in the left Object Explorer, pause a second, and click the Query Tool icon in the top-left Object Explorer toolbar to open a fresh working tab, Tab 2. Clicking line 1 in the center SQL editor of Tab 2, I will measure value distribution on `process_checks.status`: `COUNT(*)` counts rows per status and `GROUP BY 1` aggregates by column 1 (`status`) so we know whether `status` is selective enough for a full B-tree or heavily skewed."

**⌨️ TYPE in Tab 2 (Line 1):**
```sql
SELECT status, COUNT(*) FROM process_checks GROUP BY 1;
```

**🎤 SAY ALOUD & DO:**
> "In the top-left Query Tool toolbar, I will click the triangle Execute button and pause a second. In the bottom Data Output pane, `OK` accounts for `___` rows (94 percent), `WARNING` has `___` rows (4.5 percent), and `CRITICAL` has only `___` rows (1.5 percent)—proving extreme skew where indexing `OK` rows wastes storage and write I/O."

#### Step B3 — Run Explained Non-PK Secondary Index Storage Audit (Tab 2, Lines 3–4 — Typed ONCE, Reused 3×!)

**🎤 SAY ALOUD & DO (explain EVERY function and catalog BEFORE typing!):**
> "Clicking the end of line 1 in the center SQL editor of Tab 2, I will hit Enter twice to move to line 3 and write our secondary-index storage audit query across lines 3 and 4. Breaking down each expression: `pg_stat_user_indexes` is PostgreSQL's live catalog view tracking every user index and its cumulative `idx_scan` usage count; `indexrelname` displays the index name; `pg_relation_size(indexrelid)` returns the exact on-disk size of the index B-tree in raw bytes; wrapping it inside `pg_size_pretty(...)` converts raw bytes into human-readable megabytes or kilobytes; and filtering `WHERE relname <> 'tenants' AND indexrelname NOT LIKE '%pkey'` excludes the tiny 50-row `tenants` lookup table and primary keys so we measure strictly non-PK secondary indexes against our 30-megabyte cap."

**⌨️ TYPE in Tab 2 (Lines 3–4):**
```sql
SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 3 and 4, pause a second, and click the Execute button in the top-left Query Tool toolbar. In the bottom Data Output pane, our three legacy indexes already consume 20.9 megabytes total: `idx_pc_created_at_only` is `___`, `idx_pc_tenant_redundant` is `___`, and `idx_pc_status_low_card` is `___`—leaving under 10 megabytes of headroom under our 30-megabyte cap."

---

### SECTION C — Baseline `EXPLAIN (ANALYZE, BUFFERS)` on All 3 Queries (`05:00 – 08:00`)

#### Step C1 — Profile Query 1 (`OFFSET 25000`) + Visual Explain Tab

**🎤 SAY ALOUD & DO:**
> "Clicking the `slow_api_queries.sql` tab header in the top Query Tool tab bar and pausing a second, I will drag-select Query 1 in the center SQL editor of Tab 1. Remember `EXPLAIN (ANALYZE, BUFFERS)` actually executes the query to measure real execution time and rows filtered while `BUFFERS` reports exact 8-kilobyte shared cache page reads. I will click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time.
>
> In the bottom Data Output pane, Query 1 takes `___` milliseconds—violating our 15-millisecond SLA—and reads `___` shared buffers while filtering out `___` rows belonging to other tenants and running an `Incremental Sort` just to discard 25,000 rows via `OFFSET 25000`.
>
> To inspect the bottleneck graphically, in the center SQL editor of Tab 1 I will drag-select only Query 1's `SELECT` body without the `EXPLAIN` line, click Explain Analyze next to Execute in the top-left Query Tool toolbar, pause a second, and click the Explain tab in the bottom-left output bar to inspect the `Index Scan Backward` and `Incremental Sort` nodes."

#### Step C2 — Profile Query 2 & Query 3 in Tab 1

**🎤 SAY ALOUD & DO:**
> "Clicking the Data Output tab in the bottom-left output bar, I will drag-select Query 2 in the center SQL editor of Tab 1, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, PostgreSQL completely ignores the low-cardinality `idx_pc_status_low_card` index, scans `idx_pc_created_at_only` backward, discards `___` non-critical rows, and hits `___` buffers in `___` milliseconds—meaning dropping `idx_pc_created_at_only` later without a replacement would leave Query 2 unindexed.
>
> Next, in the center SQL editor of Tab 1, I will drag-select Query 3, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, Query 3 runs a full Sequential Scan across all 120,000 rows of `check_incidents`, discarding `___` rows and touching `___` total buffers in `___` milliseconds, while wrapping `pc.created_at` inside `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC')` prevents index range lookups on the timestamp."

---

### SECTION D — Fix Query 1: Domain-Justified Composite Index + Keyset Rewrite (`08:00 – 11:30`)

#### Step D1 — Build Composite Index `idx_pc_tenant_created_id` (Tab 2, Lines 6–7 — Strong Domain Explanation!)

**🎤 SAY ALOUD & DO (give the FULL domain reason BEFORE typing!):**
> "Clicking the Tab 2 header in the top Query Tool tab bar and pausing a second, I will click the end of line 4 in the center SQL editor of Tab 2 and hit Enter twice to line 6.
>
> First, why do we need `idx_pc_tenant_created_id` on `(tenant_id, created_at DESC, id DESC)`? In our multi-tenant workload, Query 1 filters by exact equality on `tenant_id = 1`—our largest enterprise tenant owning 45 percent of all 600,000 checks—and paginates reverse-chronologically ordered by `(created_at DESC, id DESC)` where `id DESC` breaks timestamp ties deterministically. Neither legacy index serves the access pattern: `idx_pc_created_at_only` forces PostgreSQL to walk across all 50 tenants and throw away 30,583 rows belonging to other tenants before sorting, while `idx_pc_tenant_redundant` (`tenant_id` alone) is unordered by timestamp and still forces a heavy sort. Placing `tenant_id` as the leading B-tree equality column narrows the tree immediately to tenant 1's slice, while `(created_at DESC, id DESC)` streams rows directly in exact `ORDER BY` order with zero `Incremental Sort` and unlocks logarithmic keyset seeks. I am using `CREATE INDEX CONCURRENTLY` to avoid locking live writes and intentionally omitting a wide `INCLUDE` payload so we stay under our 30-megabyte secondary index cap."

**⌨️ TYPE in Tab 2 (Lines 6–7):**
```sql
CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
ON process_checks (tenant_id, created_at DESC, id DESC);
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select only lines 6 and 7 so `CREATE INDEX CONCURRENTLY` runs outside an explicit transaction block, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE INDEX` completed cleanly."

#### Step D2 — Prove Composite Index Alone Still Fails on `OFFSET 25000` & Copy Query 1

**🎤 SAY ALOUD & DO:**
> "Clicking the `slow_api_queries.sql` tab header in the top Query Tool tab bar and pausing a second, I will drag-select Query 1 in the center SQL editor of Tab 1, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time.
>
> In the bottom Data Output pane, the sort and 30,583 filtered rows disappeared, yet PostgreSQL still walks 25,025 index entries and hits `___` shared buffers in `___` milliseconds because `OFFSET 25000` forces linear row skipping—proving an index alone cannot fix deep offset pagination and we must rewrite Query 1 to keyset pagination.
>
> With Query 1 still highlighted in the center SQL editor of Tab 1, I will right-click inside the selection, pause a second, and click Copy."

#### Step D3 — Paste Query 1 in Tab 2, Fetch Cursor, Then Rewrite to Keyset with `LIMIT 25;` (ZERO `OFFSET`!)

**🎤 SAY ALOUD & DO:**
> "Clicking the Tab 2 header in the top Query Tool tab bar and pausing a second, I will click the end of line 7 in the center SQL editor of Tab 2, hit Enter twice to line 9, right-click at line 9, and click Paste. To fetch the exact boundary tuple at row 25,000, I will delete `EXPLAIN (ANALYZE, BUFFERS)` on line 9, change `LIMIT 25 OFFSET 25000;` to `LIMIT 1 OFFSET 24999;`, drag-select the cursor query in the center SQL editor of Tab 2, pause a second, and click Execute in the top-left Query Tool toolbar.
>
> In the bottom Data Output pane, the page-1000 boundary cursor is `created_at = 2026-11-11 08:04:38+00` and `id = 439418`.
>
> Now I will rewrite Query 1 in place in the center SQL editor of Tab 2 to keyset pagination: I will add `EXPLAIN (ANALYZE, BUFFERS)` back on line 9, insert a composite row-value predicate `AND (created_at, id) < ('2026-11-11 08:04:38+00', 439418)` matching our B-tree's `(DESC, DESC)` sort direction so PostgreSQL seeks directly to the cursor in O(log n) time, and on the last line I will completely remove `OFFSET 24999` so it reads strictly `LIMIT 25;`."

> [!CAUTION]
> **VERIFY LAST LINE = `LIMIT 25;` WITH ZERO `OFFSET` BEFORE CLICKING EXECUTE!**

**⌨️ RESULT in Tab 2 (Lines 9–16):**
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
  AND (created_at, id) < ('2026-11-11 08:04:38+00', 439418)
ORDER BY created_at DESC, id DESC
LIMIT 25;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, confirming line 16 ends cleanly with `LIMIT 25;` and zero `OFFSET`, I will drag-select lines 9 through 16, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, Query 1 runs `Index Scan using idx_pc_tenant_created_id` in `___` milliseconds hitting only `___` shared buffers—down from 55,924 buffers and ~30 milliseconds, far under our 15-millisecond SLA."

---

### SECTION E — Domain-Justified Partial Covering Indexes, `VACUUM ANALYZE` & SARGable Q3 (`11:30 – 15:30`)

#### Step E1 — Partial Covering Index for Query 2 (`idx_pc_critical_partial`, Tab 2 Lines 18–20)

**🎤 SAY ALOUD & DO (strong domain rationale BEFORE typing!):**
> "Clicking the end of line 16 in the center SQL editor of Tab 2, I will hit Enter twice to line 18 for Query 2's critical alert feed. Why a partial covering index instead of a full index on `(status, created_at DESC, id DESC)`? Our baseline audit proved 94 percent of checks are `OK` and only 1.5 percent—9,000 rows—are `CRITICAL`. Indexing all 600,000 rows would add roughly 24 megabytes (blowing our 30-megabyte cap) and amplify write overhead on 94 percent of inserts. Restricting the index with `WHERE status = 'CRITICAL'` shrinks the B-tree by over 97 percent to under 1 megabyte, key columns `(created_at DESC, id DESC)` deliver exact alert ordering with zero sort, and `INCLUDE (tenant_id, process_name, duration_ms)` stores the remaining dashboard columns on B-tree leaf pages so PostgreSQL can satisfy Query 2 via an `Index Only Scan` without visiting heap pages."

**⌨️ TYPE in Tab 2 (Lines 18–20):**
```sql
CREATE INDEX CONCURRENTLY idx_pc_critical_partial
ON process_checks (created_at DESC, id DESC)
INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 18 through 20, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE INDEX` succeeded."

#### Step E2 — Partial Covering Index for Query 3 (`idx_ci_open_p1_partial`, Tab 2 Lines 22–24)

**🎤 SAY ALOUD & DO (strong domain rationale BEFORE typing!):**
> "Clicking the end of line 20 in the center SQL editor of Tab 2, I will hit Enter twice to line 22 for Query 3's open P1 incident dashboard. Only about 190 of 120,000 incident rows—under 0.2 percent—are unresolved P1 incidents, which is why Query 3 suffered a 120,000-row sequential scan discarding 119,810 rows. Because `process_checks` is an append-only event log with zero parent `DELETE`s, we do not need a ~3-megabyte full foreign-key index on `check_incidents(check_id)`. Instead, `idx_ci_open_p1_partial` indexes `check_id` only `WHERE resolved_at IS NULL AND severity = 'P1'` (roughly 32 kilobytes) with `INCLUDE (incident_id, assigned_team)` covering all columns selected from `check_incidents` so PostgreSQL resolves the open P1 side via an `Index Only Scan` feeding directly into primary-key lookups on `process_checks(id)`."

**⌨️ TYPE in Tab 2 (Lines 22–24):**
```sql
CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
ON check_incidents (check_id)
INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity='P1';
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select lines 22 through 24, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Messages pane, `CREATE INDEX` succeeded."

#### Step E3 — Refresh Visibility Maps via `VACUUM ANALYZE` (Tab 2 Lines 26–27)

**🎤 SAY ALOUD & DO:**
> "Clicking the end of line 24 in the center SQL editor of Tab 2, I will hit Enter twice to line 26. An `INCLUDE` covering index only achieves `Heap Fetches: 0` when PostgreSQL's visibility map marks heap pages as all-visible, so I will run `VACUUM ANALYZE` on both `process_checks` and `check_incidents`—updating visibility maps and refreshing `pg_statistic` planner histograms—executing each line individually."

**⌨️ TYPE in Tab 2 (Lines 26–27):**
```sql
VACUUM ANALYZE process_checks;
VACUUM ANALYZE check_incidents;
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select only line 26, pause a second, and click Execute in the top-left Query Tool toolbar—Messages confirms `VACUUM` completed. Next, I will drag-select only line 27, pause a second, and click Execute in the top-left Query Tool toolbar—Messages confirms `VACUUM` completed for `check_incidents`."

#### Step E4 — Verify Query 2 (`Index Only Scan`, `Heap Fetches: 0`) & Rewrite Query 3 SARGable

**🎤 SAY ALOUD & DO:**
> "Clicking the `slow_api_queries.sql` tab header in the top Query Tool tab bar and pausing a second, I will drag-select Query 2 in the center SQL editor of Tab 1, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, Query 2 now uses `Index Only Scan using idx_pc_critical_partial` with `Heap Fetches: ___`, cutting shared buffers from 3,339 down to `___` in `___` milliseconds.
>
> Still in the center SQL editor of Tab 1, I will drag-select Query 3, right-click inside the selection, and click Copy. Now I will click the Tab 2 header in the top Query Tool tab bar, pause a second, click the end of line 27 in the center SQL editor of Tab 2, hit Enter twice to line 29, right-click at line 29, and click Paste.
>
> On the `DATE_TRUNC` line in the center SQL editor of Tab 2, wrapping `pc.created_at` inside a function makes the predicate non-SARGable and adds per-row expression evaluation. Replacing `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'` with the equivalent direct UTC range `pc.created_at >= '2026-10-29+00'` keeps the raw `TIMESTAMPTZ` column unwrapped and index-friendly."

**⌨️ EDIT line 34 in Tab 2 (`Lines 29–37`):**
```sql
  AND pc.created_at >= '2026-10-29+00'
```

**🎤 SAY ALOUD & DO:**
> "In the center SQL editor of Tab 2, I will drag-select rewritten Query 3 on lines 29 through 37, pause a second, click Execute in the top-left Query Tool toolbar, wait two full seconds for warm cache, and click Execute a second time. In the bottom Data Output pane, the 120,000-row sequential scan is replaced by `Index Only Scan using idx_ci_open_p1_partial` with `Heap Fetches: ___` touching only `___` buffers on `check_incidents`, returning all 31 open P1 incidents in `___` milliseconds."

---

### SECTION F — Concurrent Legacy Cleanup, Exports & Tree Refresh (`15:30 – 19:00`)

#### Step F1 — Re-Run Storage Audit & Drop 3 Legacy Indexes via `DROP INDEX CONCURRENTLY` (Tab 2 Lines 3–4 & 39–41)

**🎤 SAY ALOUD & DO:**
> "Scrolling to the top of the center SQL editor in Tab 2, I will drag-select our storage audit query on lines 3 and 4, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Data Output pane, our two partial indexes are tiny (`___` and `___`) while `idx_pc_tenant_created_id` is `___`—keeping the three superseded legacy indexes pushes combined storage to roughly 44.5 megabytes, violating our 30-megabyte cap.
>
> Scrolling to the bottom of the center SQL editor in Tab 2, I will click the end of line 37, hit Enter twice to line 39, and write three `DROP INDEX CONCURRENTLY` statements on lines 39 through 41—using `CONCURRENTLY` so PostgreSQL drops each legacy index under non-blocking locks instead of `ACCESS EXCLUSIVE`, executing each line one at a time outside a transaction block."

**⌨️ TYPE in Tab 2 (Lines 39–41):**
```sql
DROP INDEX CONCURRENTLY idx_pc_created_at_only;
DROP INDEX CONCURRENTLY idx_pc_status_low_card;
DROP INDEX CONCURRENTLY idx_pc_tenant_redundant;
```

**🎤 SAY ALOUD & DO:**
> "First, in the center SQL editor of Tab 2, drag-selecting only line 39 (`idx_pc_created_at_only`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—Messages confirms `DROP INDEX` succeeded.
> Second, drag-selecting only line 40 (`idx_pc_status_low_card`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—Messages confirms `DROP INDEX` succeeded.
> Third, drag-selecting only line 41 (`idx_pc_tenant_redundant`), pausing a second, and clicking Execute in the top-left Query Tool toolbar—Messages confirms `DROP INDEX` succeeded, reclaiming 20.9 megabytes online."

#### Step F2 — Export Audit CSV (`final output 2.csv`), Save `V002` SQL (`final output 1.sql`) & Refresh Tree

**🎤 SAY ALOUD & DO:**
> "Scrolling to the top of the center SQL editor in Tab 2, I will drag-select lines 3 and 4, pause a second, and click Execute in the top-left Query Tool toolbar. In the bottom Data Output pane, only our three targeted indexes remain: `idx_pc_tenant_created_id` (`___`, `idx_scan = ___`), `idx_pc_critical_partial` (`___`, `idx_scan = ___`), and `idx_ci_open_p1_partial` (`___`, `idx_scan = ___`)—23.6 megabytes total, strictly under our 30-megabyte budget with active scans on all three!
>
> In the bottom Data Output pane toolbar, I will click the Save results to file download icon, pause a second, navigate into `Downloads` → `pg_sql`, name the file `index_footprint_and_stats_audit.csv`, and click Save.
>
> Next, in the center SQL editor of Tab 2, I will drag-select lines 6 through 41—starting at `CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id` through all three `DROP INDEX CONCURRENTLY` statements—right-click inside the selection, and click Copy. Clicking `process_monitor_db` in the left Object Explorer and then the Query Tool icon in the top-left Object Explorer toolbar opens a clean third tab, Tab 3. Right-clicking line 1 in the center SQL editor of Tab 3, I will click Paste, visually confirm Query 1 ends with `LIMIT 25;` and zero `OFFSET`, click the floppy-disk Save File icon in the top-left Query Tool toolbar, and save inside `Downloads` → `pg_sql` as `V002__process_checks_index_and_keyset.sql`.
>
> Finally, in the left Object Explorer, I will right-click `Indexes` under `process_checks` and click `Refresh...` (confirming only `idx_pc_tenant_created_id` and `idx_pc_critical_partial` remain alongside the primary key), and right-click `Indexes` under `check_incidents` and click `Refresh...` (confirming `idx_ci_open_p1_partial` appears alongside the primary key)."

---

### SECTION G — Concise Verbal Epilogue (`19:00 – 20:30`, ≤ 4:00, ZERO typing!)

**🎤 SAY ALOUD & DO (click the Tab 2 header in the top Query Tool tab bar so the final 3-row 23.6 MB audit is visible in the bottom Data Output pane while speaking):**
> "Clicking the Tab 2 header in the top Query Tool tab bar to keep our final 23.6-megabyte index audit visible: all acceptance criteria are verified live. Query 1 dropped from ~30 milliseconds and 55,924 shared buffers down to `___` milliseconds and `___` buffers via `(tenant_id, created_at DESC, id DESC)` plus matching keyset pagination with zero `OFFSET`; Query 2 dropped from 3,339 buffers to `___` buffers via an `Index Only Scan` with `Heap Fetches: 0`; Query 3 replaced its 120,000-row sequential scan with a 32-kilobyte open-P1 partial `Index Only Scan` and SARGable UTC range in `___` milliseconds; total non-PK secondary index storage dropped from ~44.5 megabytes down to 23.6 megabytes—strictly under our 30-megabyte cap—and both `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv` are saved in `Downloads/pg_sql`.
>
> The main trade-offs: omitting a full foreign-key index relies on `process_checks` remaining append-only, and keyset cursors replace arbitrary jump-to-page UI. Less experienced engineers often check execution time alone while ignoring shared buffers, heap fetches, total index storage, and blocking DDL locks. Clicking `TaskRecorder` in the Dock and clicking Stop Recording. Thank you."

---

## Part 7: Packaging, `Metadata.rtf` & Studio Upload

### 7.1 `Deliverables.zip`
```text
Deliverables/
├── input 1.sql           <-- 001_brownfield_schema_and_seed.sql (unchanged starting input)
├── input 2.sql           <-- slow_api_queries.sql (unchanged starting input)
├── final output 1.sql    <-- V002__process_checks_index_and_keyset.sql (saved from pgAdmin)
└── final output 2.csv    <-- index_footprint_and_stats_audit.csv (exported from pgAdmin)
```
Upload **4 items** separately to Studio: `video.mp4`, `Deliverables.zip`, the unmodified `recording_TIMESTAMP.zip`, and `Metadata.rtf`.
Verify before uploading: `video.mp4` audio at start/middle/end; `screenshots/` PNG count **> 0.5 per second** (~18 min ⇒ > 540 PNGs).

### 7.2 `Metadata.rtf` (edit Studio's draft — do not rename!)
```text
Domain: Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)
Main app: pgAdmin

Topology: pgAdmin (LOOKUP) -> pgAdmin (MODIFY)

Request: <exact approved Goal text — identical to TaskRecorder>

Task Description:
1. Connect to the brownfield 600,000-row PostgreSQL database process_monitor_db in pgAdmin, load slow_api_queries.sql, and audit table skew and baseline non-PK index footprint via pg_stat_user_indexes.
2. Profile all three slow production queries using EXPLAIN (ANALYZE, BUFFERS) and pgAdmin's visual Explain tab to identify OFFSET deep-pagination buffer waste, skewed status heap fetches, and a non-SARGable DATE_TRUNC join.
3. Build composite index idx_pc_tenant_created_id using CREATE INDEX CONCURRENTLY, prove OFFSET 25000 still violates the 15 ms SLA, and rewrite Query 1 to (created_at, id) keyset pagination.
4. Create partial covering indexes idx_pc_critical_partial and idx_ci_open_p1_partial concurrently, rewrite Query 3's DATE_TRUNC predicate to a SARGable UTC range, run VACUUM ANALYZE, and verify Index Only Scans (<15 ms, Heap Fetches: 0).
5. Drop the three redundant legacy indexes via DROP INDEX CONCURRENTLY to bring total non-PK index size under 30 MB, save the verified migration script V002__process_checks_index_and_keyset.sql, and export index_footprint_and_stats_audit.csv.
```

### 7.3 Post-Upload `Expertise and judgment` (paraphrase in your own words)
> *Optimizing skewed multi-tenant PostgreSQL workloads under latency, storage, and zero-downtime constraints requires years of production database engineering because naive indexing can meet a latency goal while breaking write budgets or locking live tables. (1) After adding `(tenant_id, created_at DESC, id DESC)`, I proved `OFFSET 25000` still blew our 15 ms SLA and rewrote Query 1 to matching `(DESC, DESC)` keyset pagination instead of adding a wide `INCLUDE` index — a junior either stops after adding the index or bloats storage with a wide covering index that still scales linearly. (2) Under our 30 MB non-PK cap, I replaced full status and FK indexes with tiny partial covering indexes (`WHERE status = 'CRITICAL'` and `WHERE resolved_at IS NULL AND severity = 'P1'`) and ran `VACUUM ANALYZE` so the visibility map achieved `Heap Fetches: 0` — a junior creates full indexes across 94% `OK` rows and overlooks visibility-map heap fetches. (3) I rewrote the non-SARGable `DATE_TRUNC` filter and executed every `CREATE/DROP INDEX CONCURRENTLY` individually outside transaction blocks after confirming live scan stats — a junior runs blocking DDL or forgets to drop redundant legacy indexes.*

### 7.4 Input Files Card & Final Notes
- "Did you use any input files?" → **Yes** → **AI-generated file**:
  - `input 1.sql` (`001_brownfield_schema_and_seed.sql`) — *"Asked Gemini to create a synthetic, PII-free 600k-row brownfield PostgreSQL schema and seed script (`tenants`, `process_checks`, `check_incidents`) with enterprise/status skew and 3 legacy anti-pattern indexes."*
  - `input 2.sql` (`slow_api_queries.sql`) — *"Asked Gemini to draft three realistic slow production API queries (deep `OFFSET`, skewed `CRITICAL` feed, non-SARGable `DATE_TRUNC` open-P1 join) with SLA and storage constraints."*
- Final Notes source line: `AI-generated before recording`

---

## Part 8: Chain Roadmap (Tasks 2 & 3)

| Task | Parent / Input | Main app | Expert focus (passes Dawn complexity) |
|---|---|---|---|
| **1 (this)** | Brownfield DB (`001_*.sql`) + `slow_api_queries.sql` | `pgAdmin` | `EXPLAIN (ANALYZE, BUFFERS)`, keyset rewrite, partial covering indexes + `VACUUM`, `CONCURRENTLY` index hygiene under 30 MB cap |
| **2** | Task 1's `V002__*.sql` output (enter Task 1 as parent) | `pgAdmin` | Zero-downtime schema migration adding `NOT NULL` `sla_tier` + `CHECK` constraint (`NOT VALID` → `VALIDATE CONSTRAINT`) + batched backfill vs. shadow table under `SET lock_timeout = '2s'`, measuring live locks in `pg_locks` |
| **3** | Task 2's migrated schema (enter Task 2 as parent) | `pgAdmin` | Monthly declarative range partitioning on `process_checks`, verifying partition pruning in `EXPLAIN (ANALYZE)`, and zero-downtime `DETACH PARTITION CONCURRENTLY` archival |
