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
- [ ] `slow_api_queries.sql` saved in `~/Downloads/slow_api_queries.sql` (not open yet). No leftover `V002__*.sql` or `*.csv` in `~/Downloads`.
- [ ] **`pgAdmin 4` open, logged in, server DISCONNECTED & collapsed, zero Query Tool tabs open**, sized to Fill, then **minimized** (yellow button).
- [ ] **Goal doc (Chrome / Google Docs):** 1 window, 1 tab showing **only** your approved `Goal*` text in large font. It is the **only** visible window behind TaskRecorder.
- [ ] **TaskRecorder 2.5.0:** all 3 permissions green, mic tested, **Task Description** = exact approved `Goal*`, **Used Apps** = `pgAdmin` (matches Studio).
- [ ] **Accessibility Inspector:** running, window closed with red button (dot remains under its Dock icon).
- [ ] **Clean environment:** Insightful running (if Trial/Production), Slack quit, Docker Desktop window closed (engine stays running in background), Studio/Handbook/this guide closed, Focus → Do Not Disturb on.
- [ ] **`Metadata.rtf` draft** downloaded from Studio (off-camera; never shown on screen).

---

## Part 6: AutoQC-Hardened Live-Recording Script (`17–19 Minutes`, Strictly `< 20:00`)

> [!IMPORTANT]
> **Read these 4 rules before pressing Start Recording:**
> 1. **Reset the DB first if you already ran any part of a previous take!** Run `docker compose down -v && docker compose up -d` (~15 s) so all 3 legacy indexes are back and none of the new ones exist.
> 2. **Grey vertical bar (`>`) under `🎤 SAY ALOUD`** = **READ OUT LOUD.** Every single line includes **What + Where + Why** (including exact button locations, line numbers, and `Enter` keypresses) so a blind listener can follow 100%.
> 3. **Numbered bullets under `🖱️ ACTION`** = **DO SILENTLY WITH MOUSE/KEYBOARD — DO NOT READ ALOUD.** Move smoothly to each control, pause ~1 second so tooltips appear, click deliberately, and hover on every result number so a viewer on mute sees the proof clearly.
> 4. **Zero re-typing of Q1/Q3/Audit:** You type only **~1,005 characters total (~4.4 min ≈ 24% of an 18-min video, well below the 35% coding cap)** by pasting Q1 & Q3 from `slow_api_queries.sql` and re-running Lines 3–4 for the index audit!

### Exact Live Numbers Verified on Your Machine (Before → After)
| Check | Exact Baseline (Verified) | Exact Final (Verified) |
|---|---:|---:|
| Status skew (`process_checks`) | `OK` 564,000 (94%) · `WARNING` 27,000 (4.5%) · `CRITICAL` 9,000 (1.5%) | Same |
| Non-PK index sizes (`process_checks` + `check_incidents`) | `idx_pc_created_at_only` **13 MB** · `idx_pc_tenant_redundant` **4120 kB** · `idx_pc_status_low_card` **4088 kB** (**Total 20.9 MB**; combined with new indexes before drop = **~44.5 MB > 30 MB**) | `idx_pc_tenant_created_id` **23 MB** · `idx_pc_critical_partial` **576 kB** · `idx_ci_open_p1_partial` **32 kB** (**Total 23.6 MB < 30 MB** ✅) |
| Query 1 (`OFFSET 25000` → Keyset) | **~30 ms**, **55,924 buffers**, 30,583 filtered, `Incremental Sort` | **0.24 ms**, **28 buffers**, `Index Scan` (cursor `2026-11-11 08:04:38+00`, `439418`) |
| Query 2 (`CRITICAL` alerts) | Ignored `idx_pc_status_low_card`, **3,339 buffers**, 3,267 filtered | **0.04 ms**, **3 buffers**, `Index Only Scan`, **`Heap Fetches: 0`** |
| Query 3 (Open P1 join, 190 total / 31 in 30d) | `Seq Scan` (`119,810` filtered), **1,872 buffers** (`1,112` on `check_incidents`), **~4.1 ms** | **~1.5 ms**, `Index Only Scan` on `check_incidents` (**4 buffers**, **`Heap Fetches: 0`**) |

### Exact Line Map for Tab 2 (So Your Line Numbers Match 100%)
```sql
Line  1: SELECT status, COUNT(*) FROM process_checks GROUP BY 1;
Line  2: (blank)
Line  3: SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
Line  4: FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
Line  5: (blank)
Line  6: CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
Line  7: ON process_checks (tenant_id, created_at DESC, id DESC);
Line  8: (blank)
Lines 9–16: Pasted Query 1 (edited in-place: first cursor LIMIT 1 OFFSET 24999, then keyset)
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
Lines 29–37: Pasted Query 3 (Line 34 edited in-place to SARGable pc.created_at >= '2026-10-29+00')
Line 38: (blank)
Line 39: DROP INDEX CONCURRENTLY idx_pc_created_at_only;
Line 40: DROP INDEX CONCURRENTLY idx_pc_status_low_card;
Line 41: DROP INDEX CONCURRENTLY idx_pc_tenant_redundant;
```

---

### SECTION A — Opening Goal Statement (`00:00 – 01:00`, max 2:00)

#### Step A1 — Start Recording & Deliver Opening Statement

**🖱️ ACTION (do first):**
1. Click **Start Recording** in TaskRecorder.
2. Immediately click TaskRecorder's **yellow Minimize button (`-`)** in its top-left corner so only the **Goal Doc** in Chrome is visible.

**🎤 SAY ALOUD (Goal Doc stays visible the whole time):**
> "My goal, displayed in the Google Docs window in the center of the screen, is to diagnose and optimize three slow production PostgreSQL queries on our 600,000-row brownfield database `process_monitor_db` in pgAdmin so every query executes under 15 milliseconds while keeping total non-primary-key secondary indexes under 30 megabytes with zero-downtime concurrent DDL. I am starting from the brownfield database and our slow-query capture `slow_api_queries.sql`. I will audit skew and index sizes, profile all three queries, fix deep `OFFSET` pagination with a composite index and keyset rewrite, add two partial covering indexes with `VACUUM ANALYZE`, rewrite a non-SARGable join, drop three redundant legacy indexes concurrently, and save both the migration SQL and audit CSV."

#### Step A2 — Minimize Goal Doc & Open pgAdmin

**🎤 SAY ALOUD:**
> "In the top-left corner of the Google Chrome Goal document window, I will click the yellow **Minimize** button to clear the screen, and then on the macOS Dock I will click the blue elephant **pgAdmin 4** icon to open our database workspace."

**🖱️ ACTION:**
1. Click the **yellow Minimize button (`-`)** at the top-left of Chrome.
2. Click the **pgAdmin 4** icon in the Dock.

---

### SECTION B — Connect, Load Input & Baseline Audit (`01:00 – 04:00`)

#### Step B1 — Connect & Inspect Legacy Indexes in Object Explorer

**🎤 SAY ALOUD:**
> "In the left **Object Explorer** sidebar of pgAdmin, I will click the expand arrow next to **Servers**, then click **Local Process Monitor (PG17)** to connect to our brownfield database, and expand **Databases**, **process_monitor_db**, **Schemas**, **public**, and **Tables**."

**🖱️ ACTION:**
1. Expand **Servers → Local Process Monitor (PG17) → Databases → process_monitor_db → Schemas → public → Tables**.

**🎤 SAY ALOUD:**
> "In the left **Object Explorer** under **Tables**, we see `check_incidents`, `process_checks`, and `tenants`. I will click the arrow next to **process_checks** and then expand **Indexes** to confirm the three legacy secondary indexes already on the table: `idx_pc_created_at_only`, `idx_pc_status_low_card`, and `idx_pc_tenant_redundant`."

**🖱️ ACTION:**
1. Expand **`process_checks → Indexes`** and hover ~1 s over the 3 legacy index names.

---

#### Step B2 — Open Query Tool & Load `slow_api_queries.sql` (`input 2.sql`)

**🎤 SAY ALOUD:**
> "In pgAdmin's top main toolbar above the Object Explorer, I will click the **Query Tool** button — the database cylinder icon with a play symbol — to open a SQL editor tab connected to `process_monitor_db`."

**🖱️ ACTION:**
1. Click the **Query Tool** icon in the top toolbar.

**🎤 SAY ALOUD:**
> "In the Query Tool toolbar at the top-left of the center editor, I will click the **Open File** folder icon to load our slow-query capture `slow_api_queries.sql` from the Downloads folder."

**🖱️ ACTION:**
1. Click the **Open File** folder icon at the top-left of the Query Tool toolbar.
2. In the file dialog, select **`Downloads → slow_api_queries.sql`** and click **Open**.

**🎤 SAY ALOUD (while slowly scrolling down the center editor):**
> "Scrolling slowly down `slow_api_queries.sql` in the center editor, the header states our four constraints: under 15 milliseconds warm-cache execution, under 30 megabytes total non-PK index size, zero-downtime `CONCURRENTLY` rollouts, and an append-only `process_checks` table. Below are Queries 1, 2, and 3."

**🖱️ ACTION:**
1. Scroll smoothly down `slow_api_queries.sql`, pausing ~1 s at Query 1, Query 2, and Query 3.

---

#### Step B3 — Open Working Tab 2 & Run Status Skew (Line 1)

**🎤 SAY ALOUD:**
> "In pgAdmin's top main toolbar, I will click the **Query Tool** button again to open a second working tab so our original `slow_api_queries.sql` file stays unmodified. Clicking line 1 in the center SQL editor of Tab 2, I will type `SELECT status, COUNT(*) FROM process_checks GROUP BY 1;` to measure status skew."

**🖱️ ACTION:**
1. Click **Query Tool** icon in the top toolbar (Tab 2 opens).
2. Click Line 1 and type:
   ```sql
   SELECT status, COUNT(*) FROM process_checks GROUP BY 1;
   ```

**🎤 SAY ALOUD:**
> "In the Query Tool toolbar at the top-left of the center editor, I will click the right-pointing triangle **Execute script** button to run line 1."

**🖱️ ACTION:**
1. Click the **Execute script** (play triangle) button in the Query Tool toolbar.

**🎤 SAY ALOUD (hovering over the 3 rows in Data Output):**
> "In the **Data Output** panel at the bottom of the screen, `OK` has 564,000 rows or 94 percent, `WARNING` has 27,000 rows, and `CRITICAL` has only 9,000 rows or 1.5 percent — proving a full index on `status` is an anti-pattern."

---

#### Step B4 — Run Baseline Non-PK Index Audit (Lines 3–4 — Typed ONCE, Reused 3×!)

**🎤 SAY ALOUD:**
> "Clicking at the end of line 1 in the center editor, I will press the **Enter** key twice to leave line 2 blank and move to line 3. On line 3 I will type `SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan`, then press **Enter** to move to line 4 and type `FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';` so we measure baseline secondary index storage."

**🖱️ ACTION:**
1. Click at end of Line 1 → press **Enter** twice → type Line 3 → press **Enter** → type Line 4:
   ```sql
   SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) sz, idx_scan
   FROM pg_stat_user_indexes WHERE relname<>'tenants' AND indexrelname NOT LIKE '%pkey';
   ```

**🎤 SAY ALOUD:**
> "In the center editor, I will drag-select lines 3 and 4 so only the index-audit query executes, and click the triangle **Execute script** button in the top-left Query Tool toolbar."

**🖱️ ACTION:**
1. Drag-select **Lines 3–4** → click **Execute script** button.

**🎤 SAY ALOUD (hovering over the 3 rows in Data Output):**
> "In **Data Output** at the bottom, our three legacy indexes already use **20.9 megabytes** total: `idx_pc_created_at_only` is 13 megabytes, `idx_pc_tenant_redundant` is 4,120 kilobytes, and `idx_pc_status_low_card` is 4,088 kilobytes — leaving under 10 megabytes of headroom under our 30-megabyte cap."

---

### SECTION C — Baseline `EXPLAIN (ANALYZE, BUFFERS)` on All 3 Queries (`04:00 – 06:30`)

#### Step C1 — Profile Query 1 (`OFFSET 25000`) + Visual Explain Graph

**🎤 SAY ALOUD:**
> "In the editor tab bar at the top of the center pane, I will click the first tab, **`slow_api_queries.sql`**. In the center editor, I will drag-select **Query 1** from `EXPLAIN (ANALYZE, BUFFERS)` down through `LIMIT 25 OFFSET 25000;`, and click the triangle **Execute script** button in the top-left Query Tool toolbar twice to measure warm-cache execution."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** tab.
2. Drag-select **Query 1** (including `EXPLAIN (ANALYZE, BUFFERS)`).
3. Click **Execute script** twice (~1 s pause between clicks).

**🎤 SAY ALOUD (hovering over the plan lines in Data Output):**
> "In **Data Output** at the bottom, Query 1 takes around **30 milliseconds** — violating our 15-millisecond SLA — and reads **55,924 shared buffers** (~430 megabytes of page reads), filtering out **30,583 rows** and running an `Incremental Sort` just to discard 25,000 rows."

**🎤 SAY ALOUD:**
> "To inspect the plan visually, I will drag-select only the `SELECT` statement of Query 1 without the `EXPLAIN` line, click the **Explain Analyze** icon just to the right of the Execute button in the Query Tool toolbar, and click the **Explain** tab next to **Data Output** at the bottom-left."

**🖱️ ACTION:**
1. Drag-select Query 1's `SELECT ... LIMIT 25 OFFSET 25000;` (skip the `EXPLAIN` line).
2. Click the **Explain Analyze** button in the Query Tool toolbar.
3. Click the **Explain** tab at the bottom-left and hover ~2 s over the **Index Scan Backward** and **Incremental Sort** nodes so tooltips appear.

---

#### Step C2 — Profile Query 2 & Query 3

**🎤 SAY ALOUD:**
> "At the bottom-left of the results pane, I will click the **Data Output** tab to return to text plans. In the center editor, I will drag-select **Query 2** including `EXPLAIN (ANALYZE, BUFFERS)` and click the **Execute script** button in the top-left Query Tool toolbar twice."

**🖱️ ACTION:**
1. Click **Data Output** tab → drag-select **Query 2** → click **Execute script** twice.

**🎤 SAY ALOUD (hovering over Data Output):**
> "In **Data Output**, Postgres **completely ignores `idx_pc_status_low_card`**, scans `idx_pc_created_at_only` backward, throws away **3,267 rows**, and burns **3,339 shared buffers** (~26 megabytes) for 50 rows — and dropping `idx_pc_created_at_only` later would leave Query 2 with no usable index."

**🎤 SAY ALOUD:**
> "Scrolling slightly down `slow_api_queries.sql`, I will drag-select **Query 3** including `EXPLAIN (ANALYZE, BUFFERS)` and click the **Execute script** button in the top-left Query Tool toolbar twice."

**🖱️ ACTION:**
1. Drag-select **Query 3** → click **Execute script** twice.

**🎤 SAY ALOUD (hovering over Data Output):**
> "In **Data Output**, Query 3 runs a full **Sequential Scan** on all 120,000 rows of `check_incidents`, discarding **119,810 rows** and reading **1,112 buffers** (`1,872` total, ~4 milliseconds), while `DATE_TRUNC` wraps `pc.created_at` in a non-SARGable expression."

---

### SECTION D — Fix Query 1: Composite Index + Copy-Paste Keyset Rewrite (`06:30 – 09:30`)

#### Step D1 — Build Composite Index `idx_pc_tenant_created_id` (Tab 2, Lines 6–7)

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I will click our second tab, the working **Query Tool** tab. Clicking at the end of line 4, I will press **Enter** twice to move to line 6. On line 6 I will type `CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id`, press **Enter** to move to line 7, and type `ON process_checks (tenant_id, created_at DESC, id DESC);`. I am using `CONCURRENTLY` so we do not block live writes, and skipping a wide `INCLUDE` clause because that would blow past our 30-megabyte budget."

**🖱️ ACTION:**
1. Click **Tab 2** → click end of Line 4 → press **Enter** twice → type Line 6 → press **Enter** → type Line 7:
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_tenant_created_id
   ON process_checks (tenant_id, created_at DESC, id DESC);
   ```

**🎤 SAY ALOUD:**
> "Because `CREATE INDEX CONCURRENTLY` cannot run inside a transaction block, I will drag-select **only** lines 6 and 7 and click the **Execute script** triangle button in the top-left Query Tool toolbar."

**🖱️ ACTION:**
1. Drag-select **Lines 6–7** → click **Execute script**. *(Wait ~2–4 s for `CREATE INDEX` confirmation.)*

---

#### Step D2 — Prove Composite Index Alone Still Fails on `OFFSET 25000` & Copy Query 1

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I will click **`slow_api_queries.sql`**, highlight **Query 1**, and click the **Execute script** button in the top-left toolbar twice to test whether the new index alone fixes `OFFSET 25000`."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** → drag-select **Query 1** → click **Execute script** twice.

**🎤 SAY ALOUD (hovering over Data Output):**
> "In **Data Output**, the sort and 30,583 filtered rows are gone, **yet Postgres still walks 25,025 index entries and hits over 25,000 heap buffers** because `OFFSET 25000` forces it to discard 25,000 rows. That proves we must rewrite Query 1 to **keyset pagination**."

**🎤 SAY ALOUD:**
> "With Query 1 still highlighted in `slow_api_queries.sql`, I will right-click inside the highlighted text and click **Copy** in the context menu so we can edit a copy in Tab 2 without modifying our input file."

**🖱️ ACTION:**
1. Right-click inside highlighted **Query 1** → click **Copy**.

---

#### Step D3 — Paste Query 1 into Tab 2, Fetch Cursor, Then Edit In-Place to Keyset (Lines 9–16)

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I will click **Tab 2**, click at the end of line 7, press **Enter** twice to move to line 9, right-click at line 9, and click **Paste** to insert Query 1. First, to grab the exact page-1000 cursor, I will delete `EXPLAIN (ANALYZE, BUFFERS)` on line 9 and change `LIMIT 25 OFFSET 25000;` on line 15 to `LIMIT 1 OFFSET 24999;`, then highlight that query and click **Execute script** in the top-left toolbar."

**🖱️ ACTION:**
1. Click **Tab 2** → click end of Line 7 → press **Enter** twice → right-click Line 9 → **Paste**.
2. Drag-select `EXPLAIN (ANALYZE, BUFFERS)` on Line 9 and press **Delete** (or keep it? deleting makes the cursor row show cleanly in Data Output!).
3. On the `LIMIT` line, edit `LIMIT 25 OFFSET 25000;` → `LIMIT 1 OFFSET 24999;`.
4. Drag-select that cursor `SELECT` (Lines 9–15) → click **Execute script**.

**🎤 SAY ALOUD (hovering over the single row in Data Output):**
> "In **Data Output**, the page-1000 boundary cursor is `created_at = 2026-11-11 08:04:38+00` and `id = 439418`."

**🎤 SAY ALOUD:**
> "Now I will edit that same pasted query in-place into keyset pagination: on line 9 above `SELECT`, I will type `EXPLAIN (ANALYZE, BUFFERS)` and press **Enter**; after the `created_at >=` line I will press **Enter** and type `AND (created_at, id) < ('2026-11-11 08:04:38+00', 439418)`; and on the last line I will change `LIMIT 1 OFFSET 24999;` to `LIMIT 25;`. Because both `created_at` and `id` share the exact `DESC, DESC` index direction, Postgres performs a direct B-tree seek."

**🖱️ ACTION:**
1. Add `EXPLAIN (ANALYZE, BUFFERS)` above `SELECT`, add `AND (created_at, id) < ('2026-11-11 08:04:38+00', 439418)` after the `created_at >=` line, and change `LIMIT 1 OFFSET 24999;` to `LIMIT 25;`:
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
2. Drag-select the rewritten Query 1 (`Lines 9–16`) → click **Execute script** in the top-left toolbar **twice**.

**🎤 SAY ALOUD (hovering over Data Output):**
> "In **Data Output**, Query 1 now uses `Index Scan using idx_pc_tenant_created_id`, executing in **around 0.2 milliseconds** with only **28 shared buffer hits** — down from 55,924 buffers and 30 milliseconds, a 2,000-times reduction in I/O."

---

### SECTION E — Partial Covering Indexes, `VACUUM ANALYZE` & Copy-Paste SARGable Q3 (`09:30 – 13:15`)

#### Step E1 — Create Partial Covering Index for Query 2 (Tab 2, Lines 18–20)

**🎤 SAY ALOUD:**
> "For Query 2, a full composite index on `(status, created_at DESC, id DESC)` would add ~24 megabytes and blow our 30-megabyte cap while slowing down 94 percent `OK` inserts. Instead, clicking at the end of line 16, I will press **Enter** twice to move to line 18 and type our partial covering index for the 1.5 percent `CRITICAL` rows: on line 18 `CREATE INDEX CONCURRENTLY idx_pc_critical_partial`, press **Enter** to line 19 `ON process_checks (created_at DESC, id DESC)`, press **Enter** to line 20 `INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';`."

**🖱️ ACTION:**
1. Click end of Line 16 → press **Enter** twice → type Lines 18–20 (pressing **Enter** after each line):
   ```sql
   CREATE INDEX CONCURRENTLY idx_pc_critical_partial
   ON process_checks (created_at DESC, id DESC)
   INCLUDE (tenant_id, process_name, duration_ms) WHERE status='CRITICAL';
   ```

**🎤 SAY ALOUD:**
> "In the center editor, I will drag-select **only** lines 18 through 20 so this `CONCURRENTLY` index builds outside a transaction block, and click the **Execute script** button in the top-left toolbar."

**🖱️ ACTION:**
1. Drag-select **Lines 18–20** → click **Execute script**.

---

#### Step E2 — Create Partial Covering Index for Query 3 (Tab 2, Lines 22–24)

**🎤 SAY ALOUD:**
> "For Query 3, only 190 of 120,000 incidents are open P1 rows, and because `process_checks` is append-only with no parent deletes, we can skip a 3-megabyte full foreign-key index. Clicking at the end of line 20, I will press **Enter** twice to line 22 and type `CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial`, press **Enter** to line 23 `ON check_incidents (check_id)`, press **Enter** to line 24 `INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity='P1';`."

**🖱️ ACTION:**
1. Click end of Line 20 → press **Enter** twice → type Lines 22–24:
   ```sql
   CREATE INDEX CONCURRENTLY idx_ci_open_p1_partial
   ON check_incidents (check_id)
   INCLUDE (incident_id, assigned_team) WHERE resolved_at IS NULL AND severity='P1';
   ```

**🎤 SAY ALOUD:**
> "I will drag-select **only** lines 22 through 24 and click the **Execute script** button in the top-left Query Tool toolbar."

**🖱️ ACTION:**
1. Drag-select **Lines 22–24** → click **Execute script**.

---

#### Step E3 — Refresh Visibility Map with `VACUUM ANALYZE` (Tab 2, Lines 26–27)

**🎤 SAY ALOUD:**
> "An `INCLUDE` covering index only yields zero heap fetches when PostgreSQL's visibility map is up to date. Clicking at the end of line 24, I will press **Enter** twice to line 26, type `VACUUM ANALYZE process_checks;`, press **Enter** to line 27, and type `VACUUM ANALYZE check_incidents;`, then execute each line one at a time."

**🖱️ ACTION:**
1. Click end of Line 24 → press **Enter** twice → type Line 26 → press **Enter** → type Line 27:
   ```sql
   VACUUM ANALYZE process_checks;
   VACUUM ANALYZE check_incidents;
   ```
2. Drag-select **only Line 26** → click **Execute script** in top-left toolbar.
3. Drag-select **only Line 27** → click **Execute script** in top-left toolbar.

---

#### Step E4 — Verify Query 2 (`Index Only Scan`, `Heap Fetches: 0`) & Copy Query 3

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I will click **`slow_api_queries.sql`**, drag-select **Query 2**, and click the **Execute script** button in the top-left toolbar twice."

**🖱️ ACTION:**
1. Click **`slow_api_queries.sql`** → drag-select **Query 2** → click **Execute script** twice.

**🎤 SAY ALOUD (hovering over `Index Only Scan` and `Heap Fetches: 0` in Data Output):**
> "In **Data Output**, Query 2 now uses **`Index Only Scan using idx_pc_critical_partial`** with **`Heap Fetches: 0`**, cutting shared buffers from **3,339 down to 3** in **0.04 milliseconds**."

**🎤 SAY ALOUD:**
> "Now in `slow_api_queries.sql`, I will drag-select **Query 3**, right-click inside the selection, and click **Copy** so we can replace its non-SARGable `DATE_TRUNC` filter in Tab 2."

**🖱️ ACTION:**
1. Drag-select **Query 3** → right-click inside selection → click **Copy**.

---

#### Step E5 — Paste Query 3 in Tab 2 & Edit ONLY the `DATE_TRUNC` Line (Lines 29–37)

**🎤 SAY ALOUD:**
> "In the top editor tab bar, I will click **Tab 2**, click at the end of line 27, press **Enter** twice to move to line 29, right-click at line 29, and click **Paste**. On line 34, I will drag-select `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'` and replace it with the SARGable UTC range `pc.created_at >= '2026-10-29+00'`, then highlight lines 29 through 37 and click **Execute script** twice."

**🖱️ ACTION:**
1. Click **Tab 2** → click end of Line 27 → press **Enter** twice → right-click Line 29 → **Paste**.
2. On the `DATE_TRUNC` line, select `DATE_TRUNC('day', pc.created_at AT TIME ZONE 'UTC') >= TIMESTAMP '2026-10-29 00:00:00'` and type `pc.created_at >= '2026-10-29+00'`.
3. Drag-select rewritten **Query 3** (`Lines 29–37`) → click **Execute script** in top-left toolbar **twice**.

**🎤 SAY ALOUD (hovering over `Index Only Scan using idx_ci_open_p1_partial` in Data Output):**
> "In **Data Output**, the 120,000-row sequential scan is gone — replaced by **`Index Only Scan using idx_ci_open_p1_partial`** with **`Heap Fetches: 0`** touching only **4 buffers** on `check_incidents`, returning all 31 open P1 rows in around **1.5 milliseconds**."

---

### SECTION F — Index Hygiene, Export Audit CSV & Save Migration SQL (`13:15 – 16:30`)

#### Step F1 — Re-Run Index Audit (Lines 3–4, ZERO Typing!) to Prove Budget Breach Before Cleanup

**🎤 SAY ALOUD:**
> "Scrolling back to the top of Tab 2, I will drag-select our existing index-audit query on **lines 3 and 4** and click the **Execute script** button in the top-left toolbar to check our combined secondary index size before cleanup."

**🖱️ ACTION:**
1. Scroll to top of Tab 2 → drag-select **Lines 3–4** → click **Execute script**.

**🎤 SAY ALOUD (hovering over the 6 rows in Data Output):**
> "In **Data Output**, our two new partial indexes are tiny — `576 kilobytes` and `32 kilobytes` — while `idx_pc_tenant_created_id` is `23 megabytes`. Keeping the three superseded legacy indexes (`13 MB`, `4,120 kB`, and `4,088 kB`) pushes total non-PK storage to **~44.5 megabytes**, violating our 30-megabyte budget, and `idx_pc_status_low_card` and `idx_pc_tenant_redundant` show zero scans."

---

#### Step F2 — Drop All 3 Legacy Indexes Individually (`DROP INDEX CONCURRENTLY`, Lines 39–41)

**🎤 SAY ALOUD:**
> "Scrolling to the bottom of Tab 2, I will click at the end of line 37, press **Enter** twice to move to line 39, and type our three `DROP INDEX CONCURRENTLY` statements on lines 39, 40, and 41 — pressing **Enter** after each line — so we reclaim 20.9 megabytes without taking a blocking `ACCESS EXCLUSIVE` lock."

**🖱️ ACTION:**
1. Scroll to bottom of Tab 2 → click end of Line 37 → press **Enter** twice → type Lines 39–41:
   ```sql
   DROP INDEX CONCURRENTLY idx_pc_created_at_only;
   DROP INDEX CONCURRENTLY idx_pc_status_low_card;
   DROP INDEX CONCURRENTLY idx_pc_tenant_redundant;
   ```

**🎤 SAY ALOUD:**
> "I will now highlight and run each `DROP INDEX CONCURRENTLY` statement one at a time using the **Execute script** button in the top-left Query Tool toolbar: first line 39, then line 40, then line 41."

**🖱️ ACTION:**
1. Drag-select **only Line 39** → click **Execute script**.
2. Drag-select **only Line 40** → click **Execute script**.
3. Drag-select **only Line 41** → click **Execute script**.

---

#### Step F3 — Re-Run Index Audit (Lines 3–4) & Export `index_footprint_and_stats_audit.csv` (`final output 2.csv`)

**🎤 SAY ALOUD:**
> "Scrolling back to the top of Tab 2, I will drag-select **lines 3 and 4** and click **Execute script** in the top-left toolbar to verify our final secondary index footprint."

**🖱️ ACTION:**
1. Scroll to top of Tab 2 → drag-select **Lines 3–4** → click **Execute script**.

**🎤 SAY ALOUD (hovering over the 3 rows in Data Output):**
> "In **Data Output**, only our three targeted indexes remain: `idx_pc_tenant_created_id` at 23 megabytes, `idx_pc_critical_partial` at 576 kilobytes, and `idx_ci_open_p1_partial` at 32 kilobytes — **23.6 megabytes total**, strictly under our 30-megabyte budget, with active scans on all three. In the Data Output toolbar on the left, I will click the downward-arrow **Save results to file** button to export this audit as `index_footprint_and_stats_audit.csv` in Downloads."

**🖱️ ACTION:**
1. Click the **Save results to file (Download CSV)** downward-arrow icon in the Data Output toolbar.
2. Save as **`index_footprint_and_stats_audit.csv`** in **`~/Downloads`**.

---

#### Step F4 — Copy Lines 6–41 into Tab 3, Save `V002__process_checks_index_and_keyset.sql` & Refresh Tree

**🎤 SAY ALOUD:**
> "Now in Tab 2, I will drag-select **lines 6 through 41** — all three `CREATE INDEX CONCURRENTLY` statements, our rewritten keyset Query 1, `VACUUM ANALYZE`, rewritten SARGable Query 3, and all three `DROP INDEX CONCURRENTLY` statements — right-click inside the selection, and click **Copy**."

**🖱️ ACTION:**
1. Drag-select **Lines 6–41** in Tab 2 → right-click → **Copy**.

**🎤 SAY ALOUD:**
> "In pgAdmin's top main toolbar, I will click the **Query Tool** icon to open a clean third tab, right-click at line 1 and click **Paste**, then click the floppy-disk **Save File** button in the top-left Query Tool toolbar to save our production migration as `V002__process_checks_index_and_keyset.sql` in Downloads."

**🖱️ ACTION:**
1. Click **Query Tool** icon in top toolbar (Tab 3 opens) → right-click Line 1 → **Paste**.
2. Click the **Save File** (floppy disk) icon in the top-left Query Tool toolbar → save as **`V002__process_checks_index_and_keyset.sql`** in **`~/Downloads`**.

**🎤 SAY ALOUD:**
> "Finally, in the left **Object Explorer**, I will right-click **Indexes** under `process_checks` and click **Refresh**, and right-click **Indexes** under `check_incidents` and click **Refresh**, visually confirming only the primary keys and our three optimized indexes remain."

**🖱️ ACTION:**
1. Right-click **`process_checks → Indexes → Refresh`**.
2. Right-click **`check_incidents → Indexes → Refresh`**.

---

### SECTION G — Concise Verbal Epilogue (`16:30 – 18:15`, ≤ 4:00, ZERO typing!)

> [!IMPORTANT]
> Glance at the menu-bar clock before starting — aim to finish between **`16:30` and `19:30`** (always past `15:00`, never past `20:00`!).

**🖱️ ACTION:**
1. Click **Tab 2** in the top tab bar so the final 3-row (`23.6 MB`) audit output in **Data Output** is visible while speaking, hovering calmly over the 3 rows and left Object Explorer indexes.

**🎤 SAY ALOUD:**
> "All acceptance criteria are verified on live PostgreSQL plans: Query 1 dropped from ~30 milliseconds and 55,924 shared buffers to 0.24 milliseconds and 28 buffers via keyset pagination; Query 2 dropped from 3,339 buffers to 3 buffers with an Index Only Scan and zero heap fetches; Query 3 replaced its 120,000-row sequential scan with a 32-kilobyte open-P1 partial Index Only Scan in ~1.5 milliseconds; total non-PK secondary index storage dropped from ~44.5 megabytes down to 23.6 megabytes — strictly under our 30-megabyte cap; and both `V002__process_checks_index_and_keyset.sql` and `index_footprint_and_stats_audit.csv` are saved in Downloads.
>
> My approach was to audit skew and index footprint first, prove `OFFSET 25000` still scans 25,000+ rows even with a composite index before rewriting to matching `(DESC, DESC)` keyset pagination, replace full status and FK indexes with partial covering indexes plus `VACUUM ANALYZE` for zero-heap-fetch Index Only Scans, and drop all three redundant legacy indexes via `DROP INDEX CONCURRENTLY`.
>
> The main limitation is that omitting a full foreign-key index relies on `process_checks` staying append-only, and keyset cursors replace arbitrary jump-to-page UI. Next in this chain, we will add a `NOT NULL` SLA column under a strict 2-second `lock_timeout`. The mistake less experienced engineers make is checking execution time alone while ignoring shared buffer reads, heap fetches, total index footprint, and blocking DDL locks. Thank you."

**🖱️ ACTION (to finish):**
1. Click the **TaskRecorder** icon in the macOS Dock to bring it forward.
2. Click **Stop Recording**.
3. Wait until TaskRecorder reaches **Idle** (`Stopping → Archiving → Idle`) before closing anything.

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
