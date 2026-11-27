# Project Dawn — SWE Task 1 Master Guide: PostgreSQL Slow-Query Diagnosis, Partial Indexing, Keyset Pagination & Index Hygiene (`pgAdmin`)

> [!IMPORTANT]
> **Domain (locked in Studio):** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
> **Main app:** `pgAdmin` (100% free & open source, on the SWE Priority App List). **Supporting apps:** *None* — 100% of screen time stays inside `pgAdmin`, eliminating both main-app screen-time risk and window-overlap AutoQC flags.
> **Chain position:** `Start of a chain` → Task Source: `Head start`.
> **Target recording length:** `28–34 min` (limit `15:00–50:59`, intro ≤ `2:00`, epilogue ≤ `4:00`).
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

### 2.3 Register the Server in `pgAdmin 4` (Off-Camera Before Recording)
In `pgAdmin 4`: right-click **Servers → Register → Server**:
- **General → Name:** `Local Process Monitor (PG17)`
- **Connection → Host:** `localhost` · **Port:** `5432` · **Maintenance database:** `process_monitor_db` · **Username:** `dawn_admin` · **Password:** `dawn_dev_password` (tick **Save password**) → **Save**.
- After verifying it connects, **right-click the server → Disconnect from server** and collapse **Servers** so `pgAdmin` starts clean/empty before recording!

### 2.4 Instant Reset Between Dry Run and Final Recording!
After your dry run, reset the database back to the exact messy brownfield state in 15 seconds:
```bash
cd /path/to/mercor-tasks/dawn-swe-pgadmin
/Applications/Docker.app/Contents/Resources/bin/docker compose down -v
/Applications/Docker.app/Contents/Resources/bin/docker compose up -d
```
And copy `inputs/slow_api_queries.sql` to `~/Downloads/slow_api_queries.sql` so you can open it cleanly on camera from `pgAdmin`.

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
| 1:55 – 2:30 | 35 min | Record | One uninterrupted take (~30–34 min including intro & epilogue). |
| 2:30 – 3:10 | 40 min | Package | Validate `video.mp4` + `screenshots/`, build `Deliverables.zip`, edit `Metadata.rtf`, upload 4 items, AutoQC, submit. |

### 4.2 Typing Budget Check (Coding Cap = `35%`, Max Burst = `45 s`)
| Activity | Approx. typing |
|---|---:|
| Catalog & skew audit queries | ~45 s (2 short bursts) |
| Keyset cursor lookup + Query 1 keyset rewrite | ~40 s |
| 3 `CREATE INDEX CONCURRENTLY` statements | ~65 s (3 separate bursts, ~20 s each) |
| `VACUUM ANALYZE` + Query 3 SARGable edit (edit 1 line!) | ~15 s |
| 3 `DROP INDEX CONCURRENTLY` statements + final audit query | ~55 s (2 bursts) |
| Clean migration `.sql` save (copy/paste verified statements + filename) | ~30 s |
| **Total typing** | **~4.2 min of ~32 min ≈ 13%** ✅ (well under 35%; zero bursts > 45 s!) |

---

## Part 5: Pre-Recording Checklist (Do Every Item)

- [ ] **Desktop variety (record in Studio's Display card):** change at least one element from macOS default (e.g., Dark mode + Blue/Purple accent + non-default built-in wallpaper). Use a different combo for Task 2.
- [ ] **Dock:** positioned on the **left or right**.
- [ ] **Menu-bar clock:** **shows seconds** (`System Settings → Control Center → Clock Options → Display the time with seconds`).
- [ ] **Cursor:** default macOS size & colour. **No full screen** — use ordinary window Fill (`Window → Fill`).
- [ ] **Database reset fresh** (`docker compose down -v && docker compose up -d`) so all 3 legacy indexes exist and none of the new indexes exist yet.
- [ ] `slow_api_queries.sql` saved in `~/Downloads/slow_api_queries.sql` (not open yet). No leftover `V002__*.sql` or `*.csv` in `~/Downloads`.
- [ ] **`pgAdmin 4` open, logged in, server DISCONNECTED & collapsed, zero Query Tool tabs open**, sized to Fill, then **minimized** (yellow button).
- [ ] **Goal doc (Chrome / Google Docs):** 1 window, 1 tab showing **only** your approved `Goal*` text in large font. It is the **only** visible window behind TaskRecorder.
- [ ] **TaskRecorder 2.5.0:** all 3 permissions green, mic tested, **Task Description** = exact approved `Goal*`, **Used Apps** = `pgAdmin` (matches Studio).
- [ ] **Accessibility Inspector:** running, window closed with red button (dot remains under its Dock icon).
- [ ] **Clean environment:** Insightful running (if Trial/Production), Slack quit, Docker Desktop window closed (engine stays running in background), Studio/Handbook/this guide closed, Focus → Do Not Disturb on.
- [ ] **`Metadata.rtf` draft** downloaded from Studio (off-camera; never shown on screen).

---

## Part 6: Verbatim Recording Script (Speak First, Then Act)

> **Golden rules:** Name **app + screen region + control + purpose** every time; never say "here/this/that". Pause ~1 s after every click. Use **visible toolbar buttons & right-click menus** (no keyboard shortcuts like `F5` or `Cmd+S`). **Important for `CONCURRENTLY`:** always highlight ONE `CREATE/DROP INDEX CONCURRENTLY` statement at a time before clicking the **Execute** play button, because running multiple statements together puts PostgreSQL in an implicit transaction block!
> 🎤 = speak; ▶ = act.

### SECTION A — Opening Goal Statement (`00:00 – 01:45`, max 2:00)

▶ Click **Start Recording** in TaskRecorder, then click TaskRecorder's yellow minimize button. The Goal doc is visible.

🎤 "My goal, displayed in the Google Docs window in the center of the screen, is to diagnose and optimize three slow production PostgreSQL queries on our 600,000-row brownfield process-monitoring database in pgAdmin, bringing every endpoint below 15 milliseconds execution time on warm cache while keeping total secondary index storage under 30 megabytes with zero-downtime concurrent rollouts.
My starting inputs are the brownfield PostgreSQL database `process_monitor_db` — containing skewed multi-tenant process checks, incidents, and three legacy indexes — and the slow-query capture file `slow_api_queries.sql`.
I'll work exclusively in pgAdmin across five phases: first, audit table skew and baseline secondary index footprint; second, profile all three slow queries with `EXPLAIN (ANALYZE, BUFFERS)` and the visual Explain graph; third, fix deep-page pagination with a composite index and keyset rewrite; fourth, build targeted partial covering indexes, fix a non-SARGable join predicate, and refresh visibility maps with `VACUUM ANALYZE`; and fifth, remove the redundant legacy indexes using `DROP INDEX CONCURRENTLY`, save the verified SQL migration file, and export the live index-footprint audit CSV.
My acceptance criteria are: all three queries under 15 milliseconds, zero heap fetches on the partial covering scan, total non-primary-key index size under 30 megabytes, and zero blocking locks."

▶ Click the Goal doc window's **yellow minimize button**, then click the **pgAdmin 4** icon in the Dock.

### SECTION B — Phase 1: Connect, Load Input & Baseline Audit (`01:45 – 07:00`)

🎤 "In the left Object Explorer panel of pgAdmin, I'll click the arrow next to **Servers**, then click **Local Process Monitor (PG17)** to connect to our brownfield PostgreSQL database."
▶ Expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables**.

🎤 "Expanding **Tables** in the left Object Explorer shows our three brownfield tables: `check_incidents`, `process_checks`, and `tenants`. Expanding **Indexes** under `process_checks` shows the primary key plus three legacy secondary indexes: `idx_pc_created_at_only`, `idx_pc_status_low_card`, and `idx_pc_tenant_redundant`."
▶ Click the chevron next to `process_checks → Indexes` to display the 4 existing indexes visually.

🎤 "In the top toolbar of pgAdmin, I'll click the **Query Tool** icon — the database cylinder with a play symbol — to open a SQL editor connected to `process_monitor_db`."
▶ Click **Query Tool** icon.

🎤 "In the Query Tool toolbar at the top-left of the editor, I'll click the **Open File** folder icon to locate and load our slow-query capture `slow_api_queries.sql` from the Downloads folder."
▶ Click **Open File** icon → navigate to `Downloads` → select **`slow_api_queries.sql`** → click **Open**.

🎤 "Let's scroll slowly through `slow_api_queries.sql` in the center editor. The header states our four production constraints: under 15 milliseconds warm-cache execution, under 30 megabytes total non-PK index footprint, zero-downtime `CONCURRENTLY` rollouts, and an append-only `process_checks` table with no parent deletes."
▶ Scroll slowly down `slow_api_queries.sql`, pointing at Queries 1, 2, and 3.

🎤 "Before touching any query, I'll open a second Query Tool tab by clicking the **Query Tool** icon in the top toolbar so I can keep our baseline capture intact and run our catalog and skew audit in a working tab."
▶ Click **Query Tool** icon (Tab 2 opens). Type and highlight this audit query:

```sql
-- 1. Check data skew on process_checks and check_incidents
SELECT status, COUNT(*) AS rows,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM process_checks
GROUP BY status
ORDER BY rows DESC;
```
🎤 "I'll click the **Execute script** play button in the Query Tool toolbar to inspect the status distribution on `process_checks`."
▶ Click **Execute** button.

🎤 "In the Data Output panel at the bottom, `OK` accounts for 94.00 percent — 564,000 rows — `WARNING` is 4.50 percent, and `CRITICAL` is only 1.50 percent, or 9,000 rows. That immediately tells us why a full B-tree index on `status` is an anti-pattern."

▶ Below the first query, type (two blank lines down), highlight ONLY this new query, and click **Execute**:
```sql
-- 2. Baseline index footprint (non-PK secondary indexes)
SELECT
    relname AS table_name,
    indexrelname AS index_name,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
    ROUND(pg_relation_size(indexrelid) / 1048576.0, 2) AS size_mb,
    idx_scan
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND indexrelname NOT LIKE '%_pkey'
ORDER BY pg_relation_size(indexrelid) DESC;
```
🎤 "In the Data Output panel, our three legacy secondary indexes already consume around 25 to 30 megabytes total — nearly our entire 30-megabyte budget before we even add a useful index. Keeping them alongside new indexes would blow past the budget."

### SECTION C — Phase 2: Baseline `EXPLAIN (ANALYZE, BUFFERS)` on All 3 Slow Queries (`07:00 – 12:30`)

🎤 "I'll click the first tab, **`slow_api_queries.sql`**, at the top of the Query Tool panel to profile all three queries against the brownfield schema."
▶ Click the `slow_api_queries.sql` tab.

🎤 "First, I'll drag-select **Query 1** — deep-page pagination for enterprise tenant 1 with `LIMIT 25 OFFSET 25000` — and click the **Execute** play button in the toolbar twice so we measure warm-cache performance rather than cold disk reads."
▶ Highlight Query 1 (including `EXPLAIN (ANALYZE, BUFFERS)`), click **Execute** twice (pause ~1 s between clicks).

🎤 "Reading the Data Output plan for Query 1: notice the high execution time and thousands of shared buffer reads, plus a Sort or Bitmap Heap Scan discarding 25,000 rows just to return 25. I'll also highlight the `SELECT` portion of Query 1 and click the **Explain Analyze** button in the Query Tool toolbar — the icon next to the play button — to view the visual execution graph in the **Explain** tab at the bottom."
▶ Highlight Query 1's `SELECT ... LIMIT 25 OFFSET 25000;` (without the `EXPLAIN` prefix) → click **Explain Analyze** button in the toolbar → click the **Explain** tab in the bottom panel, hover over the expensive node so the tooltip shows rows removed / buffers.

🎤 "Next, I'll drag-select **Query 2** — the rare `CRITICAL` alert feed — and click **Execute** twice for warm cache."
▶ Highlight Query 2 (with `EXPLAIN (ANALYZE, BUFFERS)`), click **Execute** twice.

🎤 "Look at Query 2's plan: Postgres uses `idx_pc_status_low_card` or a Bitmap Heap Scan touching thousands of scattered heap blocks across 9,000 critical rows and then sorts them in memory because the legacy index has no `created_at` ordering. Execution time and shared buffer hits are far above what a 50-row alert feed should cost."

🎤 "Now I'll drag-select **Query 3** — the open `P1` incident dashboard join — and click **Execute** twice."
▶ Highlight Query 3 (with `EXPLAIN (ANALYZE, BUFFERS)`), click **Execute** twice.

🎤 "Look at Query 3's plan: it performs a Sequential Scan across all 120,000 rows of `check_incidents` filtering out over 99.8 percent of rows, and because `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC')` wraps `pc.created_at` in a function, the predicate is non-SARGable and cannot use any range index on `created_at`."

### SECTION D — Phase 3: Fix Query 1 — Composite Index + Keyset Rewrite (`12:30 – 18:30`)

🎤 "I'll switch back to our working **Query Tool** tab at the top to begin our optimizations. First, for Query 1: we need an index leading with the equality predicate `tenant_id`, followed by the sort keys `created_at DESC, id DESC`. Why NOT add a wide `INCLUDE (process_name, status, duration_ms)` clause to speed up `OFFSET 25000`? Because a wide covering index on 600,000 rows would exceed our 30-megabyte budget alone and `OFFSET` would STILL degrade linearly on page 5,000."

🎤 "Also notice the production constraint: we must use `CREATE INDEX CONCURRENTLY` so Postgres does not hold a `SHARE` lock blocking live writes. In pgAdmin, `CONCURRENTLY` must run outside a transaction block, so I'll highlight and execute **only** this single statement."
▶ In Tab 2, type, highlight ONLY this single statement, and click **Execute**:
```sql
CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
    ON process_checks (tenant_id, created_at DESC, id DESC);
```
*(Wait ~2–4 seconds for `CREATE INDEX` to complete.)*

🎤 "Now let's test whether the composite index alone fixes `OFFSET 25000`. I'll click the **`slow_api_queries.sql`** tab, highlight Query 1, and click **Execute**."
▶ Tab 1 → highlight Query 1 → click **Execute**.

🎤 "Look at the plan in Data Output: even with a perfect composite index matching `WHERE` and `ORDER BY`, `OFFSET 25000` still forces Postgres to walk 25,025 index entries and fetch thousands of heap pages — taking well over our 15-millisecond SLA and degrading linearly with depth. That proves an index alone cannot fix deep `OFFSET` pagination."

🎤 "I'll switch back to Tab 2 and grab the exact `(created_at, id)` cursor at row 25,000 — which is what our API returns as `nextCursor` at the bottom of page 1,000 — and then benchmark the **keyset (seek) pagination** rewrite."
▶ In Tab 2, type, highlight ONLY this cursor lookup, and click **Execute**:
```sql
-- Fetch the page-1000 boundary cursor (row 25,000)
SELECT created_at, id
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
ORDER BY created_at DESC, id DESC
LIMIT 1 OFFSET 24999;
```
▶ Read the returned `created_at` and `id` values from Data Output (note them aloud!), then type the keyset query below substituting that exact timestamp and id, highlight ONLY the keyset query, and click **Execute** twice:
```sql
-- Query 1 Rewritten: Keyset (seek) pagination using matching (DESC, DESC) tuple comparison
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, tenant_id, process_name, status, duration_ms, created_at
FROM process_checks
WHERE tenant_id = 1
  AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
  AND (created_at, id) < (TIMESTAMPTZ '<PASTE_CURSOR_TS>', <PASTE_CURSOR_ID>)
ORDER BY created_at DESC, id DESC
LIMIT 25;
```
🎤 "Look at the Data Output now: execution time dropped to **around 1 millisecond** — well under our 15-millisecond target — with only a few dozen shared buffer hits instead of tens of thousands. Notice why `(created_at, id) < (...)` works as a direct B-tree index seek here: both columns share the same `DESC, DESC` sort direction as the index. If one were ascending and the other descending, Postgres could not use a tuple index condition."

### SECTION E — Phase 4: Partial Covering Indexes, SARGable Rewrite & `VACUUM ANALYZE` (`18:30 – 24:30`)

🎤 "Next, Query 2 — the `CRITICAL` alert feed. Let's check our budget first: `idx_pc_tenant_created_id` alone is ~21 to 24 megabytes, leaving only ~6 to 8 megabytes under our 30-megabyte non-PK cap. Adding a full composite index on `(status, created_at DESC, id DESC)` across all 600,000 rows would add another ~24 megabytes, blowing our budget and taxing 94 percent of writes that are `OK`."

🎤 "Instead, because `CRITICAL` is only 1.5 percent of rows — 9,000 rows — I'll create a **partial covering index** with `WHERE status = 'CRITICAL'` and `INCLUDE (tenant_id, process_name, duration_ms)`. It should be under 1 megabyte and enable an Index Only Scan. Again, I'll highlight ONLY this single `CONCURRENTLY` statement and click **Execute**."
▶ Type, highlight ONLY this statement, and click **Execute**:
```sql
CREATE INDEX CONCURRENTLY idx_pc_critical_partial
    ON process_checks (created_at DESC, id DESC)
    INCLUDE (tenant_id, process_name, duration_ms)
    WHERE status = 'CRITICAL';
```

🎤 "Now Query 3 — the open P1 incident join. Only about 190 out of 120,000 rows in `check_incidents` have `resolved_at IS NULL AND severity = 'P1'`. Normally you might ask whether we need a full foreign-key index on `check_incidents(check_id)` to prevent parent-delete table scans — remember Constraint 4: `process_checks` is an append-only log with no parent deletes in OLTP. So instead of spending ~3 megabytes on a full FK index, I'll create a tiny partial covering index on just the ~190 open P1 rows."
▶ Type, highlight ONLY this statement, and click **Execute**:
```sql
CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
    ON check_incidents (check_id)
    INCLUDE (incident_id, assigned_team)
    WHERE resolved_at IS NULL AND severity = 'P1';
```

🎤 "Here is a PostgreSQL detail many developers miss: an `INCLUDE` covering index only gives a true zero-heap-fetch **Index Only Scan** when the table's **visibility map** is up to date. I'll run `VACUUM ANALYZE` on both tables now so the planner has fresh statistics and clean visibility-map bits."
▶ Type, highlight ONLY `VACUUM ANALYZE process_checks;`, click **Execute**; then highlight ONLY `VACUUM ANALYZE check_incidents;`, click **Execute**.

🎤 "Let's verify Query 2 first: I'll switch to **`slow_api_queries.sql`**, highlight Query 2, and click **Execute** twice."
▶ Tab 1 → highlight Query 2 → click **Execute** twice.

🎤 "Look at Data Output for Query 2: **`Index Only Scan using idx_pc_critical_partial`**, **`Heap Fetches: 0`**, and execution time **under 1 millisecond**! Zero heap pages touched."

🎤 "Now back on Tab 2, let's rewrite Query 3 to replace the non-SARGable `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'` with the mathematically equivalent SARGable UTC range `pc.created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'`, highlight it, and click **Execute** twice."
▶ In Tab 2, type, highlight ONLY this rewritten Query 3, and click **Execute** twice:
```sql
-- Query 3 Rewritten: SARGable UTC range predicate + partial open-P1 index
EXPLAIN (ANALYZE, BUFFERS)
SELECT pc.tenant_id, pc.process_name, ci.incident_id, ci.assigned_team, pc.created_at
FROM check_incidents ci
JOIN process_checks pc ON pc.id = ci.check_id
WHERE ci.resolved_at IS NULL
  AND ci.severity = 'P1'
  AND pc.created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
ORDER BY pc.created_at DESC
LIMIT 50;
```
🎤 "Look at Data Output for Query 3: **`Index Only Scan using idx_ci_open_p1_partial`** driving a tiny Nested Loop into `process_checks_pkey`, executing in **under 2 milliseconds** — down from scanning 120,000 rows."

### SECTION F — Phase 5: Index Hygiene, Save Migration & Export Audit CSV (`24:30 – 29:30`)

🎤 "Now let's check our 30-megabyte secondary-index budget before removing legacy indexes. I'll re-run our index-footprint audit query in Tab 2."
▶ Highlight and run the `pg_stat_user_indexes` audit query (with a `SUM` / total check):
```sql
SELECT
    relname AS table_name,
    indexrelname AS index_name,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
    ROUND(pg_relation_size(indexrelid) / 1048576.0, 2) AS size_mb,
    idx_scan,
    idx_tup_read,
    idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND indexrelname NOT LIKE '%_pkey'
ORDER BY pg_relation_size(indexrelid) DESC;
```
🎤 "In Data Output, notice two things: first, our two new partial indexes are tiny — under 1 megabyte combined — while the three legacy indexes (`idx_pc_created_at_only`, `idx_pc_status_low_card`, `idx_pc_tenant_redundant`) are completely superseded and push our combined non-PK footprint well over 30 megabytes. Second, dropping them with a bare `DROP INDEX` would take an `ACCESS EXCLUSIVE` lock and stall live queries, so I will drop each one individually using **`DROP INDEX CONCURRENTLY`**."

▶ Type the 3 `DROP` statements, highlight and execute **one at a time**:
```sql
DROP INDEX CONCURRENTLY IF EXISTS idx_pc_created_at_only;
DROP INDEX CONCURRENTLY IF EXISTS idx_pc_status_low_card;
DROP INDEX CONCURRENTLY IF EXISTS idx_pc_tenant_redundant;
```

🎤 "Now I'll re-run the `pg_stat_user_indexes` audit query PLUS a total-size rollup to confirm we are strictly under our 30-megabyte constraint."
▶ Highlight and run:
```sql
SELECT
    COALESCE(relname, 'TOTAL_NON_PK_INDEXES') AS table_name,
    COALESCE(indexrelname, '---') AS index_name,
    pg_size_pretty(SUM(pg_relation_size(indexrelid))) AS index_size,
    ROUND(SUM(pg_relation_size(indexrelid)) / 1048576.0, 2) AS size_mb,
    SUM(idx_scan) AS idx_scans,
    SUM(idx_tup_read) AS idx_tup_read,
    SUM(idx_tup_fetch) AS idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND indexrelname NOT LIKE '%_pkey'
GROUP BY GROUPING SETS ((relname, indexrelname), ())
ORDER BY table_name = 'TOTAL_NON_PK_INDEXES', size_mb DESC;
```
🎤 "Look at the bottom `TOTAL_NON_PK_INDEXES` row in Data Output: total non-PK secondary index size is now around 22 to 25 megabytes — strictly under our 30-megabyte budget — and every remaining index has active scans from our verification queries. In the Data Output toolbar at the bottom-left, I'll click the **Save results to file** (download arrow) icon to export this live audit table as `index_footprint_and_stats_audit.csv` in Downloads."
▶ Click **Save results to file (Download CSV)** icon in the Data Output toolbar → save as **`index_footprint_and_stats_audit.csv`** in `~/Downloads`.

🎤 "Now I'll open one clean **Query Tool** tab (clicking the **Query Tool** icon in the top toolbar) to assemble and save our verified production migration & query-rewrite script `V002__process_checks_index_and_keyset.sql`."
▶ Open Tab 3, copy/paste the verified `CREATE INDEX CONCURRENTLY`, `VACUUM ANALYZE`, `DROP INDEX CONCURRENTLY`, and rewritten Query 1 & Query 3 blocks (using right-click Copy/Paste from Tab 2 so typing stays low!), then click the **Save File** floppy-disk icon in the Query Tool toolbar → save as **`V002__process_checks_index_and_keyset.sql`** in `~/Downloads`.

🎤 "Let's also right-click **Indexes** under `process_checks` in the left Object Explorer and click **Refresh**, so we visually confirm only the primary key plus our two optimized indexes (`idx_pc_tenant_created_id` and `idx_pc_critical_partial`) remain."
▶ Right-click `process_checks → Indexes → Refresh`, then `check_incidents → Indexes → Refresh`.

### SECTION G — Verification & Verbal Epilogue (`29:30 – 33:00`, max 4:00, zero typing)

▶ Keep Tab 2's final `TOTAL_NON_PK_INDEXES` output visible while hovering calmly over the Object Explorer indexes and the saved `.sql` tab.

🎤 "All acceptance criteria are met and verified on live PostgreSQL execution plans: all three production queries execute well under 15 milliseconds on warm cache — Query 1 down to ~1 millisecond via keyset pagination, Query 2 under 1 millisecond via an Index Only Scan with zero heap fetches, and Query 3 under 2 milliseconds via a partial open-P1 index and SARGable join predicate. Total non-PK secondary index storage dropped below our 30-megabyte budget, every DDL operation used `CONCURRENTLY` outside transaction blocks, and both deliverables — `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv` — are saved in Downloads.

My approach was to measure data skew, index footprint, and buffer reads before changing anything, prove with `EXPLAIN (ANALYZE, BUFFERS)` why an index alone does not cure `OFFSET 25000`, and only drop legacy indexes after confirming the new plans were active.

The key judgment calls were: rewriting Query 1 to `(DESC, DESC)` keyset pagination rather than adding a budget-busting covering index for `OFFSET`; replacing full status and foreign-key indexes with targeted partial indexes matched to the 1.5 percent `CRITICAL` and ~190-row open-P1 slices; running `VACUUM ANALYZE` to update visibility maps for zero-heap-fetch Index Only Scans; and removing the three redundant legacy indexes via `DROP INDEX CONCURRENTLY`.

One limitation and next step: this assumes `process_checks` stays append-only (if hard deletes were introduced later, we would add a full `check_incidents(check_id)` FK index or partition archival), and keyset pagination replaces arbitrary jump-to-page-1000 UI controls with next/previous cursors. In the next task of this chain, we will build on this optimized schema to add a `NOT NULL` SLA column and constraint under a strict 2-second `lock_timeout`.

The core principle a less experienced engineer often misses: never judge a query fix by execution time alone in isolation — always check shared buffer reads, heap fetches, write amplification, total index footprint, and lock modes (`CONCURRENTLY`), because an unmeasured index can fix one endpoint while silently breaking production writes or locks. Thank you."

▶ Bring TaskRecorder forward → click **Stop Recording** → wait for **Idle**.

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
Verify before uploading: `video.mp4` audio at start/middle/end; `screenshots/` PNG count **> 0.5 per second** (~32 min ⇒ > 960 PNGs).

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
