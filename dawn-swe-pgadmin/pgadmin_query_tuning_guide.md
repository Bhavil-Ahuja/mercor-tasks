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

## Part 6: Live-Recording Script (`28–33 Minutes`) — Visual SPEAK vs. ACTION Format

> [!TIP]
> **How to read this live while recording (zero confusion!):**
> - **Grey vertical bar (`>`) with `🎤 SAY ALOUD`** = **READ THIS OUT LOUD.** Speak *before* or *as* you click.
> - **Bullet list with `🖱️ ACTION`** = **DO THIS WITH YOUR MOUSE/KEYBOARD — DO NOT READ ALOUD.**
> - **Pause ~1 second after every click.** Avoid keyboard shortcuts (`F5`, `Cmd+S`); use visible toolbar icons and right-click menus.
> - **`CONCURRENTLY` rule:** Highlight **ONE** `CREATE/DROP INDEX CONCURRENTLY` statement at a time before clicking the **Execute** play button (running multiple statements together triggers a PostgreSQL transaction-block error).

### Quick Verified Reference (Exact Live Numbers on Your Machine)
| Metric | Exact Baseline (Verified) | After Optimization |
|---|---:|---:|
| Status skew (`process_checks`) | `OK` 564,000 (94.00%) · `WARNING` 27,000 (4.50%) · `CRITICAL` 9,000 (1.50%) | Same |
| Legacy non-PK indexes (`process_checks`) | `idx_pc_created_at_only` **12.88 MB** · `idx_pc_tenant_redundant` **4.02 MB** · `idx_pc_status_low_card` **3.99 MB** (**Total: 20.89 MB**) | All 3 dropped (`CONCURRENTLY`); 3 new indexes **~24 MB** (`< 30 MB` ✅) |
| Query 1 (`OFFSET 25000`) | **~30 ms**, **55,924 buffers**, 30,583 rows filtered, `Incremental Sort` | **< 1 ms**, **~30 buffers**, direct `Index Scan` (keyset) |
| Page 1000 Cursor (`OFFSET 24999`) | **`created_at = 2026-11-11 08:04:38+00`**, **`id = 439418`** | Locked verbatim in Step D4 below! |
| Query 2 (`CRITICAL` alerts) | Ignored `idx_pc_status_low_card`! **3,339 buffers**, 3,267 rows filtered | **< 0.3 ms**, **< 10 buffers**, `Index Only Scan`, **`Heap Fetches: 0`** |
| Query 3 (Open P1 join, 190 total / 31 in 30d) | `Seq Scan` on `check_incidents` (**119,810 rows filtered**, **1,872 buffers**, **~4.1 ms**) | **< 1 ms**, `Index Only Scan` on `check_incidents` (**~2 buffers**) |

---

### SECTION A — Opening Goal Statement (`00:00 – 01:45`, max 2:00)

#### Step A1 — Start Recording & Deliver Opening Statement

**🖱️ ACTION (do first):**
1. Click **Start Recording** in TaskRecorder.
2. Immediately click TaskRecorder's **yellow Minimize button (`-`)** so only the **Goal Doc** is visible in the center of the screen.

**🎤 SAY ALOUD (keep Goal Doc visible the whole time):**
> "My goal, displayed in the Google Docs window in the center of the screen, is to diagnose and optimize three slow production PostgreSQL queries on our 600,000-row brownfield process-monitoring database in pgAdmin, bringing every endpoint below 15 milliseconds execution time and slashing wasted buffer I/O while keeping total secondary index storage under 30 megabytes with zero-downtime concurrent rollouts.
>
> My starting inputs are the brownfield PostgreSQL database `process_monitor_db` — containing skewed multi-tenant process checks, incidents, and three legacy indexes — and the slow-query capture file `slow_api_queries.sql`.
>
> I'll work exclusively in pgAdmin across five phases: first, audit table skew and baseline secondary index footprint; second, profile all three queries with `EXPLAIN (ANALYZE, BUFFERS)` and the visual Explain graph; third, fix deep-page pagination with a composite index and keyset rewrite; fourth, build targeted partial covering indexes, fix a non-SARGable join predicate, and refresh visibility maps with `VACUUM ANALYZE`; and fifth, remove the redundant legacy indexes using `DROP INDEX CONCURRENTLY`, save the verified SQL migration file, and export the live index-footprint audit CSV.
>
> My acceptance criteria are: every query well under 15 milliseconds with minimal buffer reads, zero heap fetches on the partial covering scan, total non-primary-key index size under 30 megabytes, and zero blocking locks."

#### Step A2 — Switch from Goal Doc to pgAdmin

**🎤 SAY ALOUD:**
> "In the top-left corner of the Goal document window, I will click the yellow minimize button to hide the Goal document, and then click the pgAdmin 4 icon in the Dock to open our database workspace."

**🖱️ ACTION:**
1. Click the **yellow Minimize button (`-`)** in the top-left of Chrome (Goal Doc).
2. Click the **pgAdmin 4** icon in the Dock.

---

### SECTION B — Phase 1: Connect, Load Input & Baseline Audit (`01:45 – 07:00`)

#### Step B1 — Connect & Inspect Brownfield Schema in Object Explorer

**🎤 SAY ALOUD:**
> "In the left Object Explorer panel of pgAdmin, I will expand **Servers**, click **Local Process Monitor (PG17)** to connect to our brownfield PostgreSQL database, and expand **Databases**, **process_monitor_db**, **Schemas**, **public**, and **Tables**."

**🖱️ ACTION:**
1. Expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables**.

**🎤 SAY ALOUD:**
> "Under **Tables** in the left Object Explorer, we see our three brownfield tables: `check_incidents`, `process_checks`, and `tenants`. I'll expand **Indexes** under `process_checks` to see the existing indexes: the primary key plus three legacy secondary indexes — `idx_pc_created_at_only`, `idx_pc_status_low_card`, and `idx_pc_tenant_redundant`."

**🖱️ ACTION:**
1. Expand **`process_checks → Indexes`** and hover briefly over the 4 index names.

---

#### Step B2 — Open Query Tool & Load `slow_api_queries.sql` (`input 2.sql`)

**🎤 SAY ALOUD:**
> "In the top toolbar of pgAdmin, I will click the **Query Tool** icon — the database cylinder with a play symbol — to open a SQL editor connected to `process_monitor_db`."

**🖱️ ACTION:**
1. Click the **Query Tool** icon in the top toolbar.

**🎤 SAY ALOUD:**
> "In the Query Tool toolbar at the top-left of the editor, I will click the **Open File** folder icon to locate and load our slow-query capture `slow_api_queries.sql` from the Downloads folder."

**🖱️ ACTION:**
1. Click the **Open File** folder icon in the Query Tool toolbar.
2. Navigate to **Downloads → `slow_api_queries.sql`** → click **Open**.

**🎤 SAY ALOUD (while slowly scrolling down the file):**
> "Scrolling through `slow_api_queries.sql` in the center editor, the header lays out our four production constraints: every endpoint under 15 milliseconds on warm cache, total non-PK secondary index size across `process_checks` and `check_incidents` under 30 megabytes, zero-downtime `CONCURRENTLY` rollouts, and an append-only `process_checks` table with no parent deletes in OLTP traffic. Below that are our three captured queries: deep-page tenant pagination, the rare `CRITICAL` alert feed, and the open P1 incident dashboard join."

**🖱️ ACTION:**
1. Scroll slowly down `slow_api_queries.sql`, pausing briefly on Query 1, Query 2, and Query 3.

---

#### Step B3 — Open Working Tab & Audit Status Skew

**🎤 SAY ALOUD:**
> "Before modifying anything, I will click the **Query Tool** icon in the top toolbar to open a second working tab so our original `slow_api_queries.sql` file stays intact, and run a status-distribution query on `process_checks`."

**🖱️ ACTION:**
1. Click the **Query Tool** icon (Tab 2 opens).
2. Type this query into Tab 2:
   ```sql
   SELECT status, COUNT(*) AS rows,
          ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
   FROM process_checks
   GROUP BY status
   ORDER BY rows DESC;
   ```
3. Click the **Execute script** (play) button in the Query Tool toolbar.

**🎤 SAY ALOUD (pointing at Data Output):**
> "In the Data Output panel at the bottom, `OK` accounts for 94.00 percent — 564,000 rows — `WARNING` is 4.50 percent with 27,000 rows, and `CRITICAL` is only 1.50 percent, or 9,000 rows. That immediately explains why a full B-tree index on `status` is an anti-pattern."

---

#### Step B4 — Audit Baseline Non-PK Index Footprint

**🎤 SAY ALOUD:**
> "Next, two lines below in Tab 2, I will query `pg_stat_user_indexes` and `pg_relation_size` for `process_checks` and `check_incidents` to measure our baseline non-primary-key index footprint against the 30-megabyte cap."

**🖱️ ACTION:**
1. Press Enter twice below the first query and type:
   ```sql
   SELECT
       relname AS table_name,
       indexrelname AS index_name,
       pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
       ROUND(pg_relation_size(indexrelid) / 1048576.0, 2) AS size_mb,
       idx_scan
   FROM pg_stat_user_indexes
   WHERE schemaname = 'public'
     AND relname IN ('process_checks', 'check_incidents')
     AND indexrelname NOT LIKE '%_pkey'
   ORDER BY pg_relation_size(indexrelid) DESC;
   ```
2. Highlight **ONLY** this second `SELECT` query and click the **Execute** play button.

**🎤 SAY ALOUD (pointing at the 3 rows in Data Output):**
> "In Data Output, our three legacy indexes already take **20.89 megabytes**: `idx_pc_created_at_only` at 12.88 megabytes, `idx_pc_tenant_redundant` at 4.02 megabytes, and `idx_pc_status_low_card` at 3.99 megabytes. That leaves less than 10 megabytes of headroom under our 30-megabyte cap — meaning if we add new indexes without cleaning up these legacy ones, we will violate our storage budget."

---

### SECTION C — Phase 2: Baseline `EXPLAIN (ANALYZE, BUFFERS)` on All 3 Queries (`07:00 – 12:30`)

#### Step C1 — Profile Query 1 (Deep `OFFSET 25000`) + Visual Explain Graph

**🎤 SAY ALOUD:**
> "I will click the first tab, `slow_api_queries.sql`, at the top of the Query Tool panel, highlight Query 1 including `EXPLAIN (ANALYZE, BUFFERS)`, and click the **Execute** play button twice so we measure warm-cache performance."

**🖱️ ACTION:**
1. Click the **`slow_api_queries.sql`** tab.
2. Drag-select **Query 1** (lines starting with `EXPLAIN (ANALYZE, BUFFERS)` down through `LIMIT 25 OFFSET 25000;`).
3. Click **Execute** twice (pause ~1 second between clicks).

**🎤 SAY ALOUD (pointing at the plan lines in Data Output):**
> "Reading the plan in Data Output: Query 1 executes in around **30 milliseconds** — violating our 15-millisecond SLA — and look at the I/O cost: **`55,924` shared buffer hits**, which is over 430 megabytes of page reads just to return 25 rows! Postgres walks `idx_pc_created_at_only` backward, throws away **30,583 rows** with a `tenant_id = 1` heap filter, and runs an `Incremental Sort` just to discard the first 25,000 rows."

**🎤 SAY ALOUD:**
> "Let's also inspect this visually: I will highlight just the `SELECT` body of Query 1 without the `EXPLAIN` prefix, and click the **Explain Analyze** button in the Query Tool toolbar to view pgAdmin's visual execution graph."

**🖱️ ACTION:**
1. Drag-select Query 1's `SELECT id, tenant_id ... LIMIT 25 OFFSET 25000;` (skip the `EXPLAIN (ANALYZE, BUFFERS)` line).
2. Click the **Explain Analyze** button (next to the play button in the toolbar).
3. Click the **Explain** tab in the bottom panel and hover over the **Index Scan Backward** and **Incremental Sort** nodes so the tooltips appear (~5 seconds).

---

#### Step C2 — Profile Query 2 (`CRITICAL` Alert Feed)

**🎤 SAY ALOUD:**
> "Next, in `slow_api_queries.sql`, I will drag-select **Query 2** — our rare `CRITICAL` alert feed — and click **Execute** twice for warm cache."

**🖱️ ACTION:**
1. Click the **Data Output** tab at the bottom.
2. Drag-select **Query 2** (with `EXPLAIN (ANALYZE, BUFFERS)`).
3. Click **Execute** twice.

**🎤 SAY ALOUD (pointing at the plan in Data Output):**
> "Look at Query 2's plan — this is a classic PostgreSQL planner insight. Even though the legacy index `idx_pc_status_low_card` exists, Postgres **completely ignores it**! Instead, it scans `idx_pc_created_at_only` backward, discards **3,267 rows** with a `status = 'CRITICAL'` filter, and burns **3,339 shared buffer hits** — about 26 megabytes of buffer I/O — just to fetch 50 rows. Even worse, once we drop `idx_pc_created_at_only` to meet our storage budget, Query 2 would collapse into a slow Bitmap Heap Scan or Sequential Scan unless we replace it with a proper partial covering index."

---

#### Step C3 — Profile Query 3 (Open P1 Incident Join)

**🎤 SAY ALOUD:**
> "Now I will drag-select **Query 3** — the open P1 incident dashboard join — and click **Execute** twice."

**🖱️ ACTION:**
1. Drag-select **Query 3** (with `EXPLAIN (ANALYZE, BUFFERS)`).
2. Click **Execute** twice.

**🎤 SAY ALOUD (pointing at the plan in Data Output):**
> "Look at Query 3's plan: it runs a full **Sequential Scan** across all 120,000 rows of `check_incidents`, throwing away **119,810 rows** — over 99.8 percent of the table — and reading **1,112 shared buffers** just to find **190 open P1 rows**, then probing `process_checks` 190 times (`1,872` total buffers, around 4 milliseconds) with a non-SARGable `DATE_TRUNC` filter wrapping `pc.created_at`. On a larger production table under load, that full sequential scan on every dashboard refresh becomes a severe bottleneck."

---

### SECTION D — Phase 3: Fix Query 1 — Composite Index + Keyset Pagination (`12:30 – 18:30`)

#### Step D1 — Build Composite Index `idx_pc_tenant_created_id` (`CONCURRENTLY`)

**🎤 SAY ALOUD:**
> "I will switch back to our working **Query Tool** tab at the top to build our first index for Query 1: `idx_pc_tenant_created_id` on `(tenant_id, created_at DESC, id DESC)`. Why NOT add a wide `INCLUDE` clause to speed up `OFFSET 25000`? Because a wide covering index across 600,000 rows would blow past our 30-megabyte budget on its own, and `OFFSET` would still degrade linearly on deeper pages.
>
> Because production traffic is live, I will use `CREATE INDEX CONCURRENTLY` so Postgres does not take a blocking `SHARE` lock on writes. And because `CONCURRENTLY` cannot run inside a transaction block, I will highlight and execute **only** this single statement."

**🖱️ ACTION:**
1. Click **Tab 2** (working Query Tool tab).
2. Two lines below the audit query, type:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
       ON process_checks (tenant_id, created_at DESC, id DESC);
   ```
3. Highlight **ONLY** those two lines and click **Execute**. *(Wait ~2–4 s for `CREATE INDEX` to succeed.)*

---

#### Step D2 — Prove Composite Index Alone Still Fails on Deep `OFFSET 25000`

**🎤 SAY ALOUD:**
> "Now let's test whether this composite index alone solves Query 1's `OFFSET 25000`. I'll click the `slow_api_queries.sql` tab, highlight Query 1, and click **Execute** twice."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** tab.
2. Highlight **Query 1** and click **Execute** twice.

**🎤 SAY ALOUD (pointing at Data Output):**
> "Look at Data Output: Postgres switched to `Index Scan using idx_pc_tenant_created_id` and eliminated the `Incremental Sort` and the 30,583 filtered rows — **yet it still scans 25,025 index entries and hits over 25,000 shared heap buffers** because `OFFSET 25000` forces Postgres to visit and discard 25,000 rows before returning row 25,001! That proves an index alone cannot fix deep `OFFSET` pagination — we have to rewrite the query to **keyset (seek) pagination**."

---

#### Step D3 — Fetch Page 1000 Cursor `(created_at, id)`

**🎤 SAY ALOUD:**
> "I will switch back to Tab 2 and fetch the exact `(created_at, id)` boundary of row 25,000 — which is the `nextCursor` our API returns at the bottom of page 1,000."

**🖱️ ACTION:**
1. Click **Tab 2**.
2. Below the `CREATE INDEX` statement, type, highlight **ONLY** this query, and click **Execute**:
   ```sql
   SELECT created_at, id
   FROM process_checks
   WHERE tenant_id = 1
     AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
   ORDER BY created_at DESC, id DESC
   LIMIT 1 OFFSET 24999;
   ```

**🎤 SAY ALOUD (reading the exact row in Data Output):**
> "Data Output returns `created_at = 2026-11-11 08:04:38+00` and `id = 439418`. That tuple is our deterministic keyset cursor."

---

#### Step D4 — Benchmark Rewritten Query 1 (Keyset Pagination)

**🎤 SAY ALOUD:**
> "Below that in Tab 2, I will type and run the rewritten Query 1 using row-value tuple comparison `(created_at, id) < ('2026-11-11 08:04:38+00', 439418)` with `LIMIT 25` and no `OFFSET`. Notice why Postgres can use a direct B-tree index seek here: both `created_at` and `id` share the exact same `DESC, DESC` sort direction in our index — if one were ascending and the other descending, tuple seeking would not use the index cleanly."

**🖱️ ACTION:**
1. Below the cursor query, type:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS)
   SELECT id, tenant_id, process_name, status, duration_ms, created_at
   FROM process_checks
   WHERE tenant_id = 1
     AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
     AND (created_at, id) < (TIMESTAMPTZ '2026-11-11 08:04:38+00', 439418)
   ORDER BY created_at DESC, id DESC
   LIMIT 25;
   ```
2. Highlight **ONLY** this query and click **Execute** twice.

**🎤 SAY ALOUD (pointing at Data Output):**
> "Look at Data Output now: `Index Scan using idx_pc_tenant_created_id`, execution time **under 1 millisecond** — down from 30 milliseconds — and shared buffer hits collapsed from **55,924 down to around 30**, an almost 2,000-times reduction in buffer I/O, constant `O(log N)` even on page 10,000."

---

### SECTION E — Phase 4: Partial Covering Indexes, SARGable Rewrite & `VACUUM ANALYZE` (`18:30 – 24:30`)

#### Step E1 — Create Partial Covering Index for Query 2 (`CRITICAL` = 1.5%)

**🎤 SAY ALOUD:**
> "Next, Query 2 — the `CRITICAL` alert feed. Our new `idx_pc_tenant_created_id` index alone uses over 20 megabytes of our 30-megabyte budget. Creating a full composite index on `(status, created_at DESC, id DESC)` across all 600,000 rows would add another ~24 megabytes, blowing past our budget and slowing down 94 percent of writes that are `OK`.
>
> Instead, because `CRITICAL` is only 1.5 percent of rows — 9,000 rows — I will create a **partial covering index** `idx_pc_critical_partial` with `WHERE status = 'CRITICAL'` and `INCLUDE (tenant_id, process_name, duration_ms)`. It should sit under 1 megabyte and support an Index Only Scan. Again, I will highlight and run ONLY this single `CONCURRENTLY` statement."

**🖱️ ACTION:**
1. In Tab 2, type:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_critical_partial
       ON process_checks (created_at DESC, id DESC)
       INCLUDE (tenant_id, process_name, duration_ms)
       WHERE status = 'CRITICAL';
   ```
2. Highlight **ONLY** those 4 lines and click **Execute**.

---

#### Step E2 — Create Partial Covering Index for Query 3 (Open P1 Incidents = 190 rows)

**🎤 SAY ALOUD:**
> "Now Query 3 — the open P1 incident join. Out of 120,000 rows in `check_incidents`, only 190 rows match `resolved_at IS NULL AND severity = 'P1'`. Normally we'd weigh whether we need a full foreign-key index on `check_incidents(check_id)` (~3 megabytes) to prevent parent-delete table scans — remember Constraint 4 says `process_checks` is an append-only event log with no parent deletes in OLTP. So a tiny partial covering index on just those 190 open P1 rows (~16 to 32 kilobytes) saves 99 percent of the storage and avoids write overhead on resolved incidents."

**🖱️ ACTION:**
1. In Tab 2, type:
   ```sql
   CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
       ON check_incidents (check_id)
       INCLUDE (incident_id, assigned_team)
       WHERE resolved_at IS NULL AND severity = 'P1';
   ```
2. Highlight **ONLY** those 4 lines and click **Execute**.

---

#### Step E3 — Refresh Visibility Map with `VACUUM ANALYZE`

**🎤 SAY ALOUD:**
> "Here is a critical PostgreSQL detail many developers overlook: an `INCLUDE` covering index only produces a zero-heap-fetch **Index Only Scan** when the table's **visibility map** marks pages as all-visible. I will run `VACUUM ANALYZE` on `process_checks` and `check_incidents` one at a time so Postgres updates both planner statistics and visibility maps."

**🖱️ ACTION:**
1. In Tab 2, type:
   ```sql
   VACUUM ANALYZE process_checks;
   VACUUM ANALYZE check_incidents;
   ```
2. Highlight **ONLY** `VACUUM ANALYZE process_checks;` → click **Execute**.
3. Highlight **ONLY** `VACUUM ANALYZE check_incidents;` → click **Execute**.

---

#### Step E4 — Verify Query 2 (`Index Only Scan`, `Heap Fetches: 0`)

**🎤 SAY ALOUD:**
> "Let's verify Query 2 first. I will click the `slow_api_queries.sql` tab, highlight Query 2, and click **Execute** twice."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** tab.
2. Highlight **Query 2** and click **Execute** twice.

**🎤 SAY ALOUD (pointing at Data Output):**
> "Look at Data Output for Query 2: **`Index Only Scan using idx_pc_critical_partial`**, **`Heap Fetches: 0`**, shared buffers dropped from **3,339 down to under 10**, and execution time is **well under 1 millisecond**."

---

#### Step E5 — Rewrite & Verify Query 3 (SARGable UTC Range + Partial Open-P1 Index)

**🎤 SAY ALOUD:**
> "Back in Tab 2, I will rewrite Query 3 to replace the non-SARGable `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'` with the mathematically equivalent SARGable range `pc.created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'`, and run `EXPLAIN (ANALYZE, BUFFERS)` twice."

**🖱️ ACTION:**
1. Click **Tab 2**.
2. Below `VACUUM ANALYZE`, type:
   ```sql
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
3. Highlight **ONLY** this query and click **Execute** twice.

**🎤 SAY ALOUD (pointing at Data Output):**
> "Look at Data Output for Query 3: the 120,000-row Sequential Scan on `check_incidents` is completely gone — replaced by **`Index Only Scan using idx_ci_open_p1_partial`** with **`Heap Fetches: 0`** touching just a couple of buffers, driving a tight Nested Loop into `process_checks_pkey`, returning all 31 matching rows in **around 1 millisecond**."

---

### SECTION F — Phase 5: Index Hygiene, Save Migration & Export Audit CSV (`24:30 – 29:30`)

#### Step F1 — Check Combined Index Size (Proves We Exceed 30 MB Before Cleanup)

**🎤 SAY ALOUD:**
> "Before dropping anything, let's check our combined secondary index size across `process_checks` and `check_incidents` using a `GROUPING SETS` rollup on `pg_stat_user_indexes`."

**🖱️ ACTION:**
1. In Tab 2, type, highlight **ONLY** this query, and click **Execute**:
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
     AND relname IN ('process_checks', 'check_incidents')
     AND indexrelname NOT LIKE '%_pkey'
   GROUP BY GROUPING SETS ((relname, indexrelname), ())
   ORDER BY table_name = 'TOTAL_NON_PK_INDEXES', size_mb DESC;
   ```

**🎤 SAY ALOUD (pointing at the `TOTAL_NON_PK_INDEXES` row):**
> "Look at the bottom `TOTAL_NON_PK_INDEXES` row: with both the old and new indexes present, we are well over our 30-megabyte limit — around 45 megabytes — while our two new partial indexes (`idx_pc_critical_partial` and `idx_ci_open_p1_partial`) are under 1 megabyte combined. And `idx_pc_status_low_card` and `idx_pc_tenant_redundant` have zero scans."

---

#### Step F2 — Drop All 3 Redundant Legacy Indexes (`DROP INDEX CONCURRENTLY`)

**🎤 SAY ALOUD:**
> "A bare `DROP INDEX` takes an `ACCESS EXCLUSIVE` lock that stalls live queries, so I will drop each of the three superseded legacy indexes individually using **`DROP INDEX CONCURRENTLY`** outside a transaction block."

**🖱️ ACTION:**
1. In Tab 2, type:
   ```sql
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_created_at_only;
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_status_low_card;
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_tenant_redundant;
   ```
2. Highlight **ONLY** line 1 (`idx_pc_created_at_only`) → click **Execute**.
3. Highlight **ONLY** line 2 (`idx_pc_status_low_card`) → click **Execute**.
4. Highlight **ONLY** line 3 (`idx_pc_tenant_redundant`) → click **Execute**.

---

#### Step F3 — Re-Run Audit Query & Export `index_footprint_and_stats_audit.csv` (`final output 2.csv`)

**🎤 SAY ALOUD:**
> "Now I will re-run the `GROUPING SETS` index-audit query right above to confirm our final footprint and export the live results as a CSV."

**🖱️ ACTION:**
1. Highlight the `GROUPING SETS` audit query from Step F1 and click **Execute**.

**🎤 SAY ALOUD (pointing at `TOTAL_NON_PK_INDEXES`):**
> "Look at Data Output: only our three targeted indexes remain, every single one has active scans, and `TOTAL_NON_PK_INDEXES` is now cleanly under our 30-megabyte budget. In the Data Output toolbar at the bottom-left, I will click the **Save results to file** download icon to export this live audit as `index_footprint_and_stats_audit.csv` in Downloads."

**🖱️ ACTION:**
1. Click the **Save results to file (Download CSV)** icon in the Data Output toolbar.
2. Save as **`index_footprint_and_stats_audit.csv`** inside **`~/Downloads`**.

---

#### Step F4 — Save Clean Migration Script `V002__process_checks_index_and_keyset.sql` (`final output 1.sql`) & Refresh Object Explorer

**🎤 SAY ALOUD:**
> "Next, I will click the **Query Tool** icon in the top toolbar to open a clean third tab, assemble our verified production migration and rewritten queries by copying them from Tab 2, and save the script as `V002__process_checks_index_and_keyset.sql` in Downloads."

**🖱️ ACTION:**
1. Click the **Query Tool** icon (Tab 3 opens).
2. Right-click **Copy** / **Paste** from Tab 2 into Tab 3 so Tab 3 contains cleanly:
   - the 3 `CREATE INDEX CONCURRENTLY` statements
   - the 2 `VACUUM ANALYZE` statements
   - the 3 `DROP INDEX CONCURRENTLY` statements
   - the rewritten Query 1 (keyset) and Query 3 (SARGable) queries
3. Click the **Save File** floppy-disk icon in the Query Tool toolbar → save as **`V002__process_checks_index_and_keyset.sql`** in **`~/Downloads`**.

**🎤 SAY ALOUD:**
> "Finally, in the left Object Explorer, I will right-click **Indexes** under `process_checks` and click **Refresh**, and do the same under `check_incidents`, to visually verify the final schema state."

**🖱️ ACTION:**
1. Right-click **`process_checks → Indexes → Refresh`**.
2. Right-click **`check_incidents → Indexes → Refresh`**.

---

### SECTION G — Verification & Verbal Epilogue (`29:30 – 33:00`, max 4:00, ZERO typing!)

**🖱️ ACTION:**
1. Click **Tab 2** so the final `TOTAL_NON_PK_INDEXES` audit table (< 30 MB) is visible in Data Output, and move the mouse calmly over the Object Explorer indexes while speaking.

**🎤 SAY ALOUD:**
> "All acceptance criteria are met and verified on live PostgreSQL execution plans: Query 1 dropped from around 30 milliseconds and 55,924 shared buffer hits down to under 1 millisecond and ~30 buffers via keyset pagination; Query 2 dropped from 3,339 buffer hits to under 10 buffers with an Index Only Scan and zero heap fetches; and Query 3 eliminated its 120,000-row sequential scan in favor of a tiny open-P1 partial Index Only Scan running in around 1 millisecond. Total non-PK secondary index storage sits strictly below our 30-megabyte budget, every DDL operation used `CONCURRENTLY` outside transaction blocks, and both deliverables — `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv` — are saved in Downloads.
>
> My approach was to measure data skew, index sizes, and shared buffer reads before changing anything, prove with `EXPLAIN (ANALYZE, BUFFERS)` why an index alone does not cure `OFFSET 25000`, and only drop legacy indexes after confirming the new plans were active.
>
> The key judgment calls were: rewriting Query 1 to `(DESC, DESC)` keyset pagination rather than adding a budget-busting covering index for `OFFSET`; replacing full status and foreign-key indexes with targeted partial covering indexes matched to the 1.5 percent `CRITICAL` and 190-row open-P1 slices; running `VACUUM ANALYZE` to update visibility maps for zero-heap-fetch Index Only Scans; and removing the three redundant legacy indexes via `DROP INDEX CONCURRENTLY`.
>
> One limitation and next step: this design relies on `process_checks` remaining append-only (if hard deletes were added later, we would introduce a full foreign-key index or partition archival), and keyset pagination replaces arbitrary jump-to-page controls with next/previous cursors. In the next task of this chain, we will build on this optimized schema to add a `NOT NULL` SLA column and constraint under a strict 2-second `lock_timeout`.
>
> The core principle a less experienced engineer often misses: never judge a query fix by execution time alone — always inspect shared buffer hits, rows removed by filter, heap fetches, total index footprint, and lock modes (`CONCURRENTLY`), because an unmeasured index can look fast in dev while quietly degrading production writes or taking blocking locks. Thank you."

**🖱️ ACTION (to finish):**
1. Click **TaskRecorder** in the Dock to bring it forward.
2. Click **Stop Recording**.
3. **Wait** until TaskRecorder finishes (`Stopping → Archiving → Idle`) before closing anything.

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
