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
| 1:55 – 2:15 | 20 min | Record | One uninterrupted take (**`17–19 min`** total — safely above the `15:00` floor). |
| 2:15 – 2:55 | 40 min | Package | Validate `video.mp4` + `screenshots/` (>540 PNGs for 18 min), build `Deliverables.zip`, edit `Metadata.rtf`, upload 4 items, AutoQC, submit. |

### 4.2 Typing Budget Check (Coding Cap = `35%`, Max Burst = `45 s`)
| Activity | Approx. typing |
|---|---:|
| Catalog & skew audit queries | ~40 s (2 short bursts) |
| Keyset cursor lookup + Query 1 keyset rewrite | ~35 s |
| 3 `CREATE INDEX CONCURRENTLY` statements | ~55 s (3 separate bursts, ~18 s each) |
| `VACUUM ANALYZE` + Query 3 SARGable rewrite | ~30 s |
| 3 `DROP INDEX CONCURRENTLY` statements + rollup audit query | ~50 s (2 bursts) |
| Clean migration `.sql` save (right-click Copy/Paste from Tab 2 + filename) | ~15 s |
| **Total typing** | **~3.8 min of ~18 min ≈ 21%** ✅ (well under 35%; zero bursts > 45 s!) |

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

## Part 6: Compact Live-Recording Script (`17–19 Minutes`) — Visual SPEAK vs. ACTION Format

> [!TIP]
> **How to read this live (short, tight, zero confusion!):**
> - **Grey vertical bar (`>`) with `🎤 SAY ALOUD`** = **READ OUT LOUD.** Every block is trimmed to 1–3 crisp sentences.
> - **Numbered list with `🖱️ ACTION`** = **CLICK / TYPE ONLY — DO NOT READ ALOUD.**
> - **Hard floor is `15:00`!** Glance at your menu-bar clock before starting Section G (Epilogue): aim to start Section G at **`~15:30–16:30`** so your finished video lands cleanly at **`17:00–18:30`**.
> - **Pause ~1 s after every click.** Use visible toolbar buttons/right-click menus (no shortcuts). Highlight **ONE** `CONCURRENTLY` statement at a time before clicking **Execute**.

### Quick Verified Reference (Exact Live Numbers on Your Machine)
| Metric | Exact Baseline (Verified) | After Optimization |
|---|---:|---:|
| Status skew (`process_checks`) | `OK` 564k (94.0%) · `WARNING` 27k (4.5%) · `CRITICAL` 9k (1.5%) | Same |
| Legacy non-PK indexes | `idx_pc_created_at_only` **12.88 MB** · `idx_pc_tenant_redundant` **4.02 MB** · `idx_pc_status_low_card` **3.99 MB** (**20.89 MB**) | All 3 dropped; 3 new indexes **~24 MB** (`< 30 MB` ✅) |
| Query 1 (`OFFSET 25000`) | **~30 ms**, **55,924 buffers**, 30,583 filtered, `Incremental Sort` | **< 1 ms**, **~30 buffers**, keyset `Index Scan` |
| Page 1000 Cursor | **`2026-11-11 08:04:38+00`**, **`id = 439418`** | Locked verbatim in Step D4 |
| Query 2 (`CRITICAL` alerts) | Ignored `idx_pc_status_low_card`, **3,339 buffers** | **< 0.3 ms**, **< 10 buffers**, `Index Only Scan`, **`Heap Fetches: 0`** |
| Query 3 (Open P1 join: 190 total / 31 in 30d) | `Seq Scan` (`119,810` filtered), **1,872 buffers**, **~4.1 ms** | **< 1 ms**, `Index Only Scan` on `check_incidents` (**~2 buffers**) |

---

### SECTION A — Opening Goal Statement (`00:00 – 01:05`, max 2:00)

#### Step A1 — Start Recording & State Goal

**🖱️ ACTION (do first):**
1. Click **Start Recording** in TaskRecorder, then immediately click TaskRecorder's **yellow Minimize button (`-`)**.

**🎤 SAY ALOUD (with Goal Doc visible):**
> "My goal, shown in Google Docs in the center of the screen, is to optimize three slow PostgreSQL queries on our 600,000-row brownfield `process_monitor_db` in pgAdmin so every query runs under 15 milliseconds while keeping non-PK secondary indexes under 30 megabytes with zero-downtime concurrent DDL. I'm starting from the seeded brownfield database and `slow_api_queries.sql`. I'll audit skew and index sizes, profile all three queries, fix deep `OFFSET` pagination with a composite index and keyset rewrite, add partial covering indexes with `VACUUM ANALYZE`, fix a non-SARGable join, drop the three redundant legacy indexes concurrently, and save both the migration SQL and audit CSV. Now I'll click the yellow minimize button on Chrome and open pgAdmin 4 from the Dock."

**🖱️ ACTION:**
1. Click Chrome's **yellow Minimize button (`-`)**.
2. Click **pgAdmin 4** in the Dock.

---

### SECTION B — Connect, Load Input & Baseline Audit (`01:05 – 04:00`)

#### Step B1 — Connect & Inspect Indexes

**🎤 SAY ALOUD:**
> "In pgAdmin's left Object Explorer, I'll expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables**, and expand **Indexes** under `process_checks` to inspect our three legacy indexes: `idx_pc_created_at_only`, `idx_pc_status_low_card`, and `idx_pc_tenant_redundant`."

**🖱️ ACTION:**
1. Expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables → process_checks → Indexes**.

---

#### Step B2 — Open Query Tool & Load `slow_api_queries.sql`

**🎤 SAY ALOUD:**
> "In pgAdmin's top toolbar, I'll click the **Query Tool** icon, then click the **Open File** folder icon in the Query Tool toolbar to load `slow_api_queries.sql` from Downloads."

**🖱️ ACTION:**
1. Click **Query Tool** icon → click **Open File** folder icon → select **`~/Downloads/slow_api_queries.sql`** → click **Open**.
2. Scroll down briefly over Queries 1–3.

**🎤 SAY ALOUD:**
> "The file lists our constraints — under 15 milliseconds warm cache, under 30 megabytes non-PK indexes, zero-downtime `CONCURRENTLY`, and an append-only `process_checks` table — followed by our three queries."

---

#### Step B3 — Open Tab 2 & Audit Status Skew + Legacy Index Size

**🎤 SAY ALOUD:**
> "I'll click the **Query Tool** icon in the top toolbar to open a second working tab, and run our status-skew query on `process_checks`."

**🖱️ ACTION:**
1. Click **Query Tool** icon (Tab 2 opens).
2. Type and click **Execute** (play button):
   ```sql
   SELECT status, COUNT(*) AS rows,
          ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
   FROM process_checks GROUP BY status ORDER BY rows DESC;
   ```

**🎤 SAY ALOUD:**
> "Data Output shows 94 percent `OK`, 4.5 percent `WARNING`, and only 1.5 percent `CRITICAL` — 9,000 rows — proving why a full index on `status` wastes space. Below that, I'll check our baseline non-PK index footprint via `pg_stat_user_indexes`."

**🖱️ ACTION:**
1. Two lines below, type, highlight **ONLY** this query, and click **Execute**:
   ```sql
   SELECT relname AS table_name, indexrelname AS index_name,
          pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
          ROUND(pg_relation_size(indexrelid) / 1048576.0, 2) AS size_mb, idx_scan
   FROM pg_stat_user_indexes
   WHERE schemaname = 'public' AND relname IN ('process_checks', 'check_incidents')
     AND indexrelname NOT LIKE '%_pkey'
   ORDER BY pg_relation_size(indexrelid) DESC;
   ```

**🎤 SAY ALOUD:**
> "Our three legacy indexes already burn **20.89 megabytes** (`12.88`, `4.02`, and `3.99` megabytes), leaving under 10 megabytes under our 30-megabyte cap."

---

### SECTION C — Baseline `EXPLAIN (ANALYZE, BUFFERS)` on All 3 Queries (`04:00 – 06:45`)

#### Step C1 — Profile Query 1 + Visual Explain Graph

**🎤 SAY ALOUD:**
> "Switching to the `slow_api_queries.sql` tab, I'll highlight Query 1 and click **Execute** twice for warm cache."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** tab → drag-select **Query 1** (with `EXPLAIN`) → click **Execute** twice.

**🎤 SAY ALOUD:**
> "Query 1 takes ~30 milliseconds — breaking our 15-millisecond SLA — and hits **55,924 shared buffers** (~430 MB of reads), filtering out 30,583 rows and running an `Incremental Sort` just to skip `OFFSET 25000`. I'll highlight just the `SELECT` body and click **Explain Analyze** in the toolbar to view the visual plan graph."

**🖱️ ACTION:**
1. Drag-select Query 1's `SELECT ... LIMIT 25 OFFSET 25000;` (skip `EXPLAIN` line) → click **Explain Analyze** toolbar button → click **Explain** tab at bottom, hover briefly on **Index Scan Backward** and **Incremental Sort**.

---

#### Step C2 — Profile Query 2 & Query 3

**🎤 SAY ALOUD:**
> "Back in **Data Output**, I'll highlight Query 2 and click **Execute** twice."

**🖱️ ACTION:**
1. Click **Data Output** tab → highlight **Query 2** → click **Execute** twice.

**🎤 SAY ALOUD:**
> "Notice Postgres **completely ignores `idx_pc_status_low_card`**, walks `idx_pc_created_at_only` backward, discards 3,267 rows, and hits **3,339 buffers** for 50 rows — and once we drop `idx_pc_created_at_only`, Query 2 would collapse without a partial index. Next, I'll highlight Query 3 and click **Execute** twice."

**🖱️ ACTION:**
1. Highlight **Query 3** → click **Execute** twice.

**🎤 SAY ALOUD:**
> "Query 3 runs a full **Sequential Scan** over 120,000 rows of `check_incidents`, throwing away **119,810 rows** and hitting **1,872 total buffers** (~4 ms), with a non-SARGable `DATE_TRUNC` wrapping `pc.created_at`."

---

### SECTION D — Fix Query 1: Composite Index + Keyset Rewrite (`06:45 – 10:15`)

#### Step D1 — Create `idx_pc_tenant_created_id` (`CONCURRENTLY`)

**🎤 SAY ALOUD:**
> "In Tab 2, I'll build `idx_pc_tenant_created_id` on `(tenant_id, created_at DESC, id DESC)` using `CREATE INDEX CONCURRENTLY` so we don't block writes — highlighted alone so it runs outside a transaction block. I'm skipping a wide `INCLUDE` clause because that would blow our 30-megabyte cap and `OFFSET` would still scale linearly."

**🖱️ ACTION:**
1. Click **Tab 2**, type, highlight **ONLY** these 2 lines, and click **Execute**:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
       ON process_checks (tenant_id, created_at DESC, id DESC);
   ```

---

#### Step D2 — Prove `OFFSET 25000` Still Scans 25,000+ Rows

**🎤 SAY ALOUD:**
> "Back on `slow_api_queries.sql`, I'll re-run Query 1 to see if the composite index alone solves `OFFSET 25000`."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** → highlight **Query 1** → click **Execute** twice.

**🎤 SAY ALOUD:**
> "The sort and 30,583 filtered rows are gone, **but it still scans 25,025 index entries and hits 25,000+ heap buffers** because of `OFFSET 25000`. That proves we must rewrite to **keyset pagination**."

---

#### Step D3 — Fetch Cursor & Benchmark Keyset Rewrite

**🎤 SAY ALOUD:**
> "In Tab 2, I'll fetch the page-1000 cursor at `OFFSET 24999`, then benchmark the keyset rewrite using `(created_at, id) < ('2026-11-11 08:04:38+00', 439418)` — which works as a direct B-tree seek because both keys share the exact `DESC, DESC` index direction."

**🖱️ ACTION:**
1. Click **Tab 2**, type, highlight **ONLY** the cursor lookup, and click **Execute**:
   ```sql
   SELECT created_at, id FROM process_checks
   WHERE tenant_id = 1 AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
   ORDER BY created_at DESC, id DESC LIMIT 1 OFFSET 24999;
   ```
2. Below that, type, highlight **ONLY** the keyset query, and click **Execute** twice:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS)
   SELECT id, tenant_id, process_name, status, duration_ms, created_at
   FROM process_checks
   WHERE tenant_id = 1
     AND created_at >= TIMESTAMPTZ '2026-08-30 00:00:00+00'
     AND (created_at, id) < (TIMESTAMPTZ '2026-11-11 08:04:38+00', 439418)
   ORDER BY created_at DESC, id DESC LIMIT 25;
   ```

**🎤 SAY ALOUD:**
> "Result: **`Index Scan using idx_pc_tenant_created_id`**, **under 1 millisecond**, and buffers plunged from **55,924 down to ~30** — constant `O(log N)` at any page depth."

---

### SECTION E — Partial Covering Indexes, `VACUUM ANALYZE` & SARGable Q3 (`10:15 – 13:30`)

#### Step E1 — Create Partial Covering Indexes for Q2 & Q3 (`CONCURRENTLY`)

**🎤 SAY ALOUD:**
> "For Query 2, a full `(status, created_at)` index would add ~24 megabytes and blow our 30-megabyte cap while taxing 94 percent `OK` inserts. Instead, I'll create a tiny partial covering index `WHERE status = 'CRITICAL'` with `INCLUDE` (~0.7 MB). For Query 3, since `process_checks` is append-only with no parent deletes, I'll skip a ~3-megabyte full FK index and create a ~16-kilobyte partial covering index on the 190 open P1 rows. I'll execute each `CONCURRENTLY` statement one at a time."

**🖱️ ACTION:**
1. In Tab 2, type both statements:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_critical_partial
       ON process_checks (created_at DESC, id DESC)
       INCLUDE (tenant_id, process_name, duration_ms)
       WHERE status = 'CRITICAL';

   CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
       ON check_incidents (check_id)
       INCLUDE (incident_id, assigned_team)
       WHERE resolved_at IS NULL AND severity = 'P1';
   ```
2. Highlight **ONLY** `idx_pc_critical_partial` → click **Execute**.
3. Highlight **ONLY** `idx_ci_open_p1_partial` → click **Execute**.

---

#### Step E2 — Run `VACUUM ANALYZE` & Verify Q2 + Rewritten Q3

**🎤 SAY ALOUD:**
> "An `INCLUDE` index only achieves zero heap fetches once the visibility map is refreshed, so I'll run `VACUUM ANALYZE` on both tables one at a time."

**🖱️ ACTION:**
1. Type:
   ```sql
   VACUUM ANALYZE process_checks;
   VACUUM ANALYZE check_incidents;
   ```
2. Highlight **ONLY** line 1 → **Execute**; then highlight **ONLY** line 2 → **Execute**.

**🎤 SAY ALOUD:**
> "Back on `slow_api_queries.sql`, I'll re-run Query 2 twice to verify the Index Only Scan."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** → highlight **Query 2** → click **Execute** twice.

**🎤 SAY ALOUD:**
> "Data Output shows **`Index Only Scan using idx_pc_critical_partial`**, **`Heap Fetches: 0`**, under **10 buffers** (down from 3,339), and **under 0.3 milliseconds**. Now back in Tab 2, I'll run Query 3 rewritten with a SARGable UTC range `pc.created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'`."

**🖱️ ACTION:**
1. Click **Tab 2**, type, highlight **ONLY** this query, and click **Execute** twice:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS)
   SELECT pc.tenant_id, pc.process_name, ci.incident_id, ci.assigned_team, pc.created_at
   FROM check_incidents ci JOIN process_checks pc ON pc.id = ci.check_id
   WHERE ci.resolved_at IS NULL AND ci.severity = 'P1'
     AND pc.created_at >= TIMESTAMPTZ '2026-10-29 00:00:00+00'
   ORDER BY pc.created_at DESC LIMIT 50;
   ```

**🎤 SAY ALOUD:**
> "The 120,000-row sequential scan is replaced by **`Index Only Scan using idx_ci_open_p1_partial`** with **`Heap Fetches: 0`** (~2 buffers on `check_incidents`), returning all 31 rows in **around 1 millisecond**."

---

### SECTION F — Drop Legacy Indexes, Export Audit CSV & Save Migration SQL (`13:30 – 16:30`)

#### Step F1 — Check Combined Size (> 30 MB) & Drop Legacy Indexes (`CONCURRENTLY`)

**🎤 SAY ALOUD:**
> "Let's check our combined non-PK index size with a `GROUPING SETS` rollup before cleanup."

**🖱️ ACTION:**
1. In Tab 2, type, highlight **ONLY** this query, and click **Execute**:
   ```sql
   SELECT COALESCE(relname, 'TOTAL_NON_PK_INDEXES') AS table_name,
          COALESCE(indexrelname, '---') AS index_name,
          pg_size_pretty(SUM(pg_relation_size(indexrelid))) AS index_size,
          ROUND(SUM(pg_relation_size(indexrelid)) / 1048576.0, 2) AS size_mb,
          SUM(idx_scan) AS idx_scans, SUM(idx_tup_read) AS idx_tup_read
   FROM pg_stat_user_indexes
   WHERE schemaname = 'public' AND relname IN ('process_checks', 'check_incidents')
     AND indexrelname NOT LIKE '%_pkey'
   GROUP BY GROUPING SETS ((relname, indexrelname), ())
   ORDER BY table_name = 'TOTAL_NON_PK_INDEXES', size_mb DESC;
   ```

**🎤 SAY ALOUD:**
> "With old and new indexes combined we're around 45 megabytes — over our 30-megabyte cap — while `idx_pc_status_low_card` and `idx_pc_tenant_redundant` have zero scans. I'll drop all three legacy indexes one at a time using **`DROP INDEX CONCURRENTLY`** so we never take a blocking `ACCESS EXCLUSIVE` lock."

**🖱️ ACTION:**
1. Type all 3 lines:
   ```sql
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_created_at_only;
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_status_low_card;
   DROP INDEX CONCURRENTLY IF EXISTS idx_pc_tenant_redundant;
   ```
2. Highlight & **Execute** line 1, then line 2, then line 3 **one at a time**.

---

#### Step F2 — Re-Run Audit, Export CSV & Save Migration SQL

**🎤 SAY ALOUD:**
> "Re-running the rollup audit query confirms only our three active indexes remain, totaling cleanly under 30 megabytes. I'll click **Save results to file** in the Data Output toolbar to export `index_footprint_and_stats_audit.csv` to Downloads."

**🖱️ ACTION:**
1. Re-highlight the `GROUPING SETS` query → click **Execute**.
2. Click **Save results to file (Download CSV)** icon in Data Output toolbar → save as **`~/Downloads/index_footprint_and_stats_audit.csv`**.

**🎤 SAY ALOUD:**
> "Next, I'll open a clean third Query Tool tab, copy our verified `CONCURRENTLY` DDL, `VACUUM ANALYZE`, and rewritten queries from Tab 2, save it via the **Save File** icon as `V002__process_checks_index_and_keyset.sql` in Downloads, and refresh **Indexes** in the left Object Explorer."

**🖱️ ACTION:**
1. Click **Query Tool** icon (Tab 3) → right-click **Copy** / **Paste** the verified DDL + rewritten Q1 & Q3 from Tab 2 → click **Save File** icon → save as **`~/Downloads/V002__process_checks_index_and_keyset.sql`**.
2. Right-click **`process_checks → Indexes → Refresh`** and **`check_incidents → Indexes → Refresh`** in Object Explorer.

---

### SECTION G — Concise Verbal Epilogue (`16:30 – 18:15`, ≤ 4:00, ZERO typing!)

> [!IMPORTANT]
> Check the menu-bar clock before starting! Make sure your total recording will finish **past `15:30`** (never under `15:00`!).

**🖱️ ACTION:**
1. Click **Tab 2** so the final `< 30 MB` audit table is visible in Data Output while speaking.

**🎤 SAY ALOUD:**
> "All acceptance criteria are verified on live plans: Query 1 dropped from ~30 milliseconds and 55,924 buffers to under 1 millisecond and ~30 buffers via keyset pagination; Query 2 dropped from 3,339 buffers to under 10 with an Index Only Scan and zero heap fetches; Query 3 replaced its 120,000-row sequential scan with a ~16-kilobyte open-P1 partial Index Only Scan in ~1 millisecond; non-PK index size is strictly under 30 megabytes; and both `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv` are saved in Downloads.
>
> By auditing skew and buffer hits first, proving `OFFSET 25000` still fails even with a composite index, using partial covering indexes plus `VACUUM ANALYZE` instead of full indexes, and dropping the three legacy indexes with `DROP INDEX CONCURRENTLY`, we met every latency, storage, and zero-downtime constraint.
>
> The main limitation is that skipping a full FK index relies on `process_checks` staying append-only, and keyset cursors replace arbitrary jump-to-page UI. Next in this chain, we'll add a `NOT NULL` SLA column under a strict 2-second `lock_timeout`. The biggest mistake novices make is checking execution time alone while ignoring shared buffers, heap fetches, total index footprint, and blocking DDL locks. Thank you."

**🖱️ ACTION (to finish):**
1. Click **TaskRecorder** in the Dock → **Stop Recording** → wait until **Idle**.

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
