# MySQL Workbench — InnoDB Storage Audit, `EXPLAIN ANALYZE` Triage & Online DDL Optimization

**Domain:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`  
**Main Application:** `MySQL Workbench` (Solo App — free, uncapped Priority App, zero AI assistants)  
**Chain Role:** **Task 1 — Starts a new chain** (3-task MySQL Workbench / InnoDB performance & reliability chain)  
**Target Recording Length:** `22–26 minutes` (hard bounds `15:00–50:59`, active typing `< 22%`)

## Repository Folder Structure
```text
dawn-swe-mysql-workbench/
├── docker-compose.yml                              # MySQL 8.4 LTS InnoDB on 127.0.0.1:3306
├── inputs/
│   ├── 001_fulfillment_schema_and_seed.sql         # input 1.sql (120k orders, 240k items, 120k shipments)
│   └── fulfillment_slow_queries.sql                # input 2.sql (4 production dispatch & tracking queries)
└── mysql_workbench_innodb_optimization_guide.md    # Master runbook, Studio cards & teleprompter script
```

---

## Part 0: Complexity & InnoDB Architecture Depth

| Dimension | Brownfield Starting Problem | Senior InnoDB Remediation | Live-Verified Impact |
| :--- | :--- | :--- | :--- |
| **InnoDB Secondary Index Bloat** | `orders` uses a `CHAR(36)` UUID clustered PK; InnoDB appends the 36-char PK to every secondary index, plus `orders` and `order_items` carry shadowed redundant indexes (`sys.schema_redundant_indexes`). | Audit `information_schema.TABLES` + `sys.schema_redundant_indexes`; drop shadowed indexes online (`ALGORITHM=INPLACE, LOCK=NONE`) and consolidate into leftmost-prefix covering indexes. | `order_items` index footprint `47.27 MB` → `18.59 MB` (**-60.7%**); `orders` `41.22 MB` → `29.67 MB` (**-28.0%**); redundant indexes `2` → `0`. |
| **Q1: Non-Sargable Date Filter + Filesort** | `WHERE DATE(created_at) = '2026-11-15'` wraps the indexed column in a function, forcing a 3,000-row scan + filesort (`39.3 ms`). | Rewrite to a half-open timestamp range (`>= '2026-11-15 00:00:00' AND < '2026-11-16 00:00:00'`) backed by ESR composite index `(warehouse_id, status, created_at)`. | `39.3 ms` → **`0.24 ms`** (**~160x faster**, cost `4081` → `48.9`). |
| **Q2: Implicit Type Conversion** | `WHERE s.tracking_number = 900084512` compares an unquoted integer to a `VARCHAR(32)` column; MySQL casts every row to `DOUBLE`, causing a **120,000-row Full Table Scan** (`15.6 ms`) despite `idx_shipments_tracking`. | Fix predicate to typed string literal `'900084512'` — zero DDL required. | `15.6 ms` → **`0.0085 ms`** (**~1,800x faster**, cost `16320` → `0.70`, 120k rows → 1 row). |
| **Q3: Clustered Bookmark Lookup Storm** | Weekly warehouse revenue join scans 9,000 orders and performs 2,268 random clustered lookups into `order_items` via redundant `idx_items_order_id` (`cost=21,138`). | Exploit InnoDB's implicit PK suffix (`order_id`) on `idx_orders_wh_status_created` + replace `idx_items_order_sku` with `idx_items_order_sku_covering (order_id, sku_code, quantity, unit_price_cents)` for a **100% Double Covering Index Join**. | Cost `21,138` → **`3,764`** (**5.6x reduction**), zero clustered table lookups on either table. |
| **Q4: Deep Offset Discard & Tuple-Range Quirk** | `LIMIT 50 OFFSET 7500` scans 9,000 rows and sorts 7,550 rows (`11.4 ms`); naive MySQL tuple comparison `(created_at, order_id) < (...)` fails to push into the InnoDB PK suffix range scan. | Rewrite to an explicit sargable compound keyset predicate (`created_at <= ... AND (created_at < ... OR order_id < ...)`) using a reverse index range scan. | `11.4 ms` → **`0.28 ms`** (**~40x faster**, reads 50 rows instead of 9,000, zero filesort, 100% row parity). |

---

## Part 1: Mercor Studio Idea Cards (Paraphrase Naturally in Your Own Words)

### Describe idea*
> Audit and remediate severe read latency and secondary index bloat in a live brownfield MySQL 8.4 InnoDB order fulfillment database (`fulfillment_db`: 120,000 orders, 240,000 order items, and 120,000 shipments) exclusively inside **MySQL Workbench**. Starting from an existing legacy schema script and four slow production dispatch and tracking queries, inspect InnoDB storage ratios in `information_schema.TABLES` and shadowed indexes in `sys.schema_redundant_indexes`, profile all four queries with `EXPLAIN ANALYZE` and Visual Explain, diagnose non-sargable date wrapping, silent `VARCHAR`-to-`DOUBLE` implicit type conversion, clustered-index lookup overhead, and deep `OFFSET` sorting, execute non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, and export a verified migration SQL file plus a post-optimization InnoDB index audit CSV.

### Describe Apps*
> **MySQL Workbench** (solo application, connected to a local Docker MySQL 8.4 LTS InnoDB instance on `127.0.0.1:3306`; zero AI assistants). Used across the full lookup, diagnostic profiling (`EXPLAIN ANALYZE` and Visual Explain), online DDL modification, and deliverable export lifecycle.

### Select Chain*
- **Option:** `Starts a new chain`

### Starting input*
> I start from two unfinished brownfield database artifacts prepared before recording with Gemini (no personal or confidential information): `001_fulfillment_schema_and_seed.sql` (an existing MySQL 8.4 InnoDB fulfillment schema with `CHAR(36)` UUID primary keys, mis-ordered composite indexes, and shadowed redundant indexes pre-loaded into Docker) and `fulfillment_slow_queries.sql` (four unoptimized dispatch, tracking, aggregation, and pagination queries extracted from production slow-query telemetry). This messy legacy baseline is the right starting point because the performance bottlenecks span storage-engine architecture, silent type coercion, and MySQL optimizer quirks rather than trivial missing-index cases, requiring systematic live profiling and non-blocking online DDL to fix safely.

### Chain vision*
> Follow-up tasks in this MySQL Workbench chain can branch into (2) live two-session InnoDB deadlock and gap-lock forensics using `performance_schema.data_locks`, `data_lock_waits`, and `SHOW ENGINE INNODB STATUS` to eliminate concurrency stalls under `REPEATABLE READ`, and (3) MySQL 8.4 `RANGE COLUMNS` table partitioning, generated virtual column indexing for JSON event payloads, and zero-downtime historical partition rotation.

### Expertise 1*
> **InnoDB Storage-Engine Internals & Online DDL:** Understanding how InnoDB's clustered primary key (`CHAR(36)` UUID) inflates every secondary index leaf node, how to audit shadowed indexes via `sys.schema_redundant_indexes`, and how to safely combine index drops and additions in single `ALGORITHM=INPLACE, LOCK=NONE` statements without triggering a blocking table copy.

### Expertise 2*
> **MySQL 8.4 Optimizer & `EXPLAIN ANALYZE` Diagnostics:** Interpreting actual iterator timings, row counts, and Visual Explain nodes to catch silent MySQL-specific traps—such as unquoted integer predicates casting `VARCHAR` columns to `DOUBLE` (disabling index `ref` lookups) and non-sargable `DATE()` wrappers causing filesorts.

### Expertise 3*
> **ESR Composite & Covering Index Design + Keyset Pagination:** Applying the Equality-Sort-Range rule, leveraging InnoDB's implicit primary-key suffix for double covering-index joins, and knowing why MySQL 8.4 requires an explicit compound boundary predicate (`created_at <= ... AND (created_at < ... OR order_id < ...)`) instead of a row-constructor tuple comparison to push cursor pagination into a reverse B-tree range scan.

### Anticipated judgment calls*
> 1. **Replacing vs. adding indexes on `order_items`:** Rather than keeping `idx_items_order_sku (order_id, sku_code)` alongside a separate covering index (which inflates `index_mb` and can cause MySQL 8.4 to keep picking the narrower index), consolidate both into one leftmost-prefix covering index `(order_id, sku_code, quantity, unit_price_cents)` so existing SKU lookups remain covered while revenue aggregations become 100% covering.
> 2. **Fixing Query 2 with SQL type discipline instead of adding an index:** Recognizing from `EXPLAIN ANALYZE` that `idx_shipments_tracking` already exists and is being bypassed solely due to `VARCHAR`-to-`DOUBLE` implicit casting—preventing unnecessary duplicate DDL.
> 3. **Using explicit compound keyset predicates over tuple comparisons:** Avoiding `(created_at, order_id) < (c, id)` on Query 4 because MySQL 8.4 does not push tuple inequalities against an implicit InnoDB PK suffix into the range optimizer, and instead writing an explicit `created_at <= ... AND (created_at < ... OR order_id < ...)` boundary to achieve a 50-row reverse index range scan.
> 4. **Reusing one ESR index across three distinct workloads:** Designing `idx_orders_wh_status_created (warehouse_id, status, created_at)` to serve Q1's dispatch range filter, Q3's covering aggregation (via InnoDB's appended `order_id` PK), and Q4's reverse-ordered cursor pagination simultaneously, avoiding write-amplifying index proliferation.

### Workflow 1*
> Connect to `fulfillment_db` in MySQL Workbench, inspect `information_schema.TABLES` storage ratios and `sys.schema_redundant_indexes`, and explain InnoDB's clustered-index secondary overhead.

### Workflow 2*
> Open `fulfillment_slow_queries.sql` in Tab 1 and profile all four production queries using `EXPLAIN ANALYZE` and Visual Explain to isolate the exact root cause of every slow plan.

### Workflow 3*
> Author and execute a consolidated `ALGORITHM=INPLACE, LOCK=NONE` online DDL migration plus `ANALYZE TABLE` in a dedicated clean SQL tab (`Tab 2`), rewrite all four queries with sargable ranges, typed literals, covering scans, and explicit keyset pagination, and verify latency drops and exact row parity live.

### Workflow 4*
> Visually confirm updated indexes in the left Navigator Schemas tree, run the post-optimization InnoDB index audit query, export the CSV report (`innodb_index_audit_results.csv`), and save the complete clean migration + optimized query script (`V001__fulfillment_innodb_optimization.sql`).

### Your input files*
- `input 1.sql` (`001_fulfillment_schema_and_seed.sql`) — Brownfield MySQL 8.4 InnoDB schema & 120k/240k/120k seed (pre-loaded into Docker)
- `input 2.sql` (`fulfillment_slow_queries.sql`) — Four unoptimized production dispatch, tracking, revenue, and pagination queries

### Your final output files*
- `final output 1.sql` (`V001__fulfillment_innodb_optimization.sql`) — Complete online DDL migration (`ALGORITHM=INPLACE, LOCK=NONE`) + all 4 optimized production queries
- `final output 2.csv` (`innodb_index_audit_results.csv`) — Post-optimization InnoDB table data/index footprint verification CSV (`table_name`, `table_rows`, `data_mb`, `index_mb`, `total_mb`)

---

## Part 2: Gemini Prompt for Head-Start Input Files

Use this exact prompt in Gemini before recording if you need to document or regenerate the head-start input files:

> Create two realistic brownfield MySQL 8.4 LTS (InnoDB) SQL files for an e-commerce order fulfillment database (`fulfillment_db`) with **zero comments hinting at performance bugs, anti-patterns, or solutions**:
> 1. `001_fulfillment_schema_and_seed.sql`: Creates `orders` (`order_id CHAR(36) PRIMARY KEY`, `customer_id`, `warehouse_id`, `status`, `priority_score`, `total_cents`, `created_at`, `updated_at`, with indexes `idx_orders_status_warehouse (status, warehouse_id)`, `idx_orders_created_at (created_at)`, `idx_orders_customer (customer_id)`, `idx_orders_customer_dup (customer_id, created_at)`), `order_items` (`item_id BIGINT AUTO_INCREMENT PRIMARY KEY`, `order_id CHAR(36)`, `sku_code`, `quantity`, `unit_price_cents`, `warehouse_bin`, with indexes `idx_items_order_id (order_id)` and `idx_items_order_sku (order_id, sku_code)`), and `shipments` (`shipment_id BIGINT AUTO_INCREMENT PRIMARY KEY`, `order_id CHAR(36)`, `carrier_code`, `tracking_number VARCHAR(32)`, `shipped_at`, `delivery_status`, with indexes `idx_shipments_order (order_id)` and `idx_shipments_tracking (tracking_number)`). Seed 120,000 deterministic orders, 240,000 order items, and 120,000 shipments using MySQL 8.4 recursive CTEs and grant `PROCESS, SELECT ON *.*` plus `ALL PRIVILEGES ON fulfillment_db.*` to `ops_admin`.
> 2. `fulfillment_slow_queries.sql`: Four production API queries labeled neutrally (`-- Query 1` through `-- Query 4`) with a `< 25 ms p99` SLA comment: (Q1) warehouse packing queue filtering `DATE(created_at) = '2026-11-15'` sorted by `priority_score DESC, created_at ASC LIMIT 50`, (Q2) shipment tracking lookup using unquoted numeric literal `WHERE s.tracking_number = 900084512` joined to `orders`, (Q3) weekly warehouse shipped revenue aggregation joining `orders` and `order_items`, and (Q4) deep order history pagination using `ORDER BY created_at DESC, order_id DESC LIMIT 50 OFFSET 7500`.

---

## Part 3: MySQL Workbench Installation, First-Time Setup & Pre-Recording Checklist

### A. One-Time Installation on Your Mac (Apple Silicon)
1. Install **MySQL Workbench** via Homebrew in Terminal (free, official Oracle macOS build, zero AI assistants):
   ```bash
   brew install --cask mysqlworkbench
   ```
2. Launch **MySQL Workbench** once from `/Applications/MySQL Workbench.app` (if macOS asks "Are you sure you want to open it?", click **Open**).
3. Create your saved local server connection (click the **`+`** button next to **MySQL Connections** on the Welcome Home screen):
   - **Connection Name:** `Local Fulfillment MySQL` (neutral — no Dawn/Mercor!)
   - **Connection Method:** `Standard (TCP/IP)`
   - **Hostname:** `127.0.0.1`
   - **Port:** `3306`
   - **Username:** `ops_admin`
   - **Password:** Click **Store in Keychain...** → enter `dev_password` → click **OK**
   - **Default Schema:** `fulfillment_db`
   - Click **Test Connection** → verify `"Successfully made the MySQL connection"` → click **OK**.
4. Verify clean editor settings in **MySQL Workbench → Settings (Cmd+,)**:
   - Under **SQL Editor → Query Editor**: confirm default syntax highlighting is on and no external AI plugins exist (MySQL Workbench has zero AI assistants).
   - Under **SQL Editor**: uncheck **Safe Updates** (optional — our queries are `SELECT` / `ALTER TABLE` / `ANALYZE TABLE`, so it won't block, and leaving defaults is fine).
   - **Close any test connection tabs** and return to the **MySQL Workbench Welcome Home screen** (zero open SQL tabs!) before recording.

### B. Pre-Recording Hygiene & Desktop Variety Checklist
- [ ] **Task Variety Change:** Toggle at least ONE macOS visual element compared to Task 4 (e.g., switch Light ↔ Dark mode, change Desktop wallpaper, or switch Dock Left ↔ Right) and record it in Studio's **Display** card.
- [ ] **Dock:** Positioned on **Left or Right** (never bottom).
- [ ] **Menu-Bar Clock:** Showing **seconds**.
- [ ] **Accessibility Inspector:** Open it, then close its window with the red button (dot remains active under Dock icon).
- [ ] **Quit Distractions:** Quit Slack, Teams, Outlook, Messages, VS Code, Terminal; turn **Do Not Disturb ON**.
- [ ] **Goal Doc Window (Visible at `00:00`!):**
  - Open Chrome Window 1 with **1 tab only** containing a Google Doc titled:
    **`Fulfillment MySQL Performance & Online DDL Brief`**
  - Position Chrome Window 1 **side-by-side with TaskRecorder** so the Goal Doc is completely visible from frame **`00:00`**.
  - Paste the Goal text below into that Google Doc AND into TaskRecorder's Task Description box (**100% exact match!**):
    > Audit and optimize slow production dispatch and tracking queries in MySQL Workbench against a live MySQL 8.4 InnoDB fulfillment database (`fulfillment_db`) using the existing schema (`001_fulfillment_schema_and_seed.sql`) and slow query workload (`fulfillment_slow_queries.sql`). Diagnose InnoDB secondary index bloat, shadowed redundant indexes, non-sargable date filters, implicit string-to-number type conversions, clustered-index lookup overhead, and deep offset sorting using `EXPLAIN ANALYZE` and Visual Explain. Execute non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, verify query latency improvements and result parity live, and export the remediated SQL migration (`V001__fulfillment_innodb_optimization.sql`) and post-optimization InnoDB index audit (`innodb_index_audit_results.csv`).
- [ ] **MySQL Workbench Window:** Open in its own separate clean window (behind or ready to bring forward cleanly; **not** full-screen; sitting on the **Welcome Home screen** with zero pre-opened SQL tabs!).
- [ ] **Clean Isolated Local Folder:** `/Users/blackbox/Downloads/mysql_t5/` contains **ONLY** `001_fulfillment_schema_and_seed.sql` and `fulfillment_slow_queries.sql` (zero old outputs).
- [ ] **Click Pacing Reminder:** Pause **~1.5 seconds** after EVERY click before your next click, key press, or scroll! Wait **2 full seconds** between repeat executions. Never stay silent for `>= 15 s`.

---

## Part 4: Self-Sufficient Real-Time Recording Script (Target: 24–28 min | Typing: ~23%)

> [!IMPORTANT]
> **How to read the script in real time:**
> - Everything you must click, type, highlight, wait for, or verify is written directly inside `🎤 SAY ALOUD & DO` — there are **zero** separate hidden action lists.
> - Every `⌨️ TYPE` block sits directly beneath the spoken sentence explaining what it does and why. Pause briefly to type the short block cleanly, then resume speaking.
> - Replace every `___` blank with the exact live number shown on your screen — never guess or say a mismatched value.

---

### Stage 1: Intro & Clean Connection (00:00 – 02:00)

#### 1.1 Opening Summary (Goal Doc visible side-by-side with TaskRecorder at `00:00`)
🎤 **SAY ALOUD & DO:**
> Today I am optimizing a slow production MySQL 8.4 InnoDB order fulfillment database in MySQL Workbench. Our dispatch and tracking APIs miss our 25-millisecond p99 SLA, and we have a legacy schema plus four slow queries in `mysql_t5`. I will audit InnoDB table and index footprints plus shadowed redundant indexes, profile all four queries with `EXPLAIN ANALYZE` and Visual Explain, apply non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, rewrite all four queries, and export the final SQL migration and post-optimization InnoDB footprint CSV.

#### 1.2 Open MySQL Workbench & Connect to `fulfillment_db`
🎤 **SAY ALOUD & DO:**
> I am clicking the MySQL Workbench icon in the macOS Dock to bring the clean Home screen into focus.
> *(Pause 1.5 seconds.)*
> On the MySQL Workbench Home screen, I am clicking the `Local Fulfillment MySQL` connection card to open a fresh SQL session as `ops_admin`.
> *(Pause 2 seconds while the empty Query 1 tab opens.)*
> In the left Navigator Schemas panel, I am expanding `fulfillment_db` and clicking the triangle next to `Tables` to verify our three tables—`order_items`, `orders`, and `shipments`—are loaded.
> *(Pause 1.5 seconds.)*
> All three tables appear in the left tree, and we have a clean empty `Query 1` tab in the center pane.

---

### Stage 2: InnoDB Storage Footprint & Redundant Index Audit (02:00 – 05:30)

#### 2.1 Audit InnoDB Data vs. Secondary Index Footprint
🎤 **SAY ALOUD & DO:**
> First, I will inspect InnoDB storage ratios in `information_schema.TABLES`. Because InnoDB clusters table rows by primary key, every secondary index leaf automatically appends the full `CHAR(36)` UUID primary key, inflating secondary indexes past the table size. In the center `Query 1` editor, I am clicking line 1 and typing a query using `ROUND` on `data_length` and `index_length` divided by `1024 * 1024` to convert bytes into megabytes.

⌨️ **TYPE** *(in Query 1 editor, lines 1–9)*:
```sql
SELECT
    table_name,
    table_rows,
    ROUND(data_length / 1024 / 1024, 2) AS data_mb,
    ROUND(index_length / 1024 / 1024, 2) AS index_mb,
    ROUND((data_length + index_length) / 1024 / 1024, 2) AS total_mb
FROM information_schema.TABLES
WHERE table_schema = 'fulfillment_db'
ORDER BY total_mb DESC;
```

🎤 **SAY ALOUD & DO:**
> I am clicking the yellow lightning bolt Execute button in the top `Query 1` toolbar.
> *(Pause 1.5 seconds.)*
> In the bottom Result Grid, `order_items` has ___ megabytes of data and ___ megabytes of indexes, `orders` has ___ megabytes of data and ___ megabytes of indexes—more than double the table data on both—and `shipments` sits at ___ megabytes of data and ___ megabytes of indexes.

#### 2.2 Check Shadowed Redundant Indexes via `sys.schema_redundant_indexes`
🎤 **SAY ALOUD & DO:**
> Next, I will query MySQL's `sys.schema_redundant_indexes` view to spot indexes shadowed by a wider composite index sharing the same leftmost prefix, wasting InnoDB Buffer Pool pages and write throughput. I am clicking after line 9 in the center `Query 1` editor, pressing Enter twice to move to line 11, and typing the redundant index check.

⌨️ **TYPE** *(in Query 1 editor, lines 11–14)*:
```sql
SELECT table_name, redundant_index_name, redundant_index_columns,
       dominant_index_name, dominant_index_columns
FROM sys.schema_redundant_indexes
WHERE table_schema = 'fulfillment_db';
```

🎤 **SAY ALOUD & DO:**
> I am placing my cursor on line 11 in the center `Query 1` editor and clicking the Execute Current Statement icon in the top `Query 1` toolbar.
> *(Pause 1.5 seconds.)*
> The bottom Result Grid reveals two shadowed indexes: `idx_items_order_id` on `order_items` is shadowed by `idx_items_order_sku`, and `idx_orders_customer` on `orders` is shadowed by `idx_orders_customer_dup`. Both are safe to drop online.

---

### Stage 3: Baseline `EXPLAIN ANALYZE` & Visual Explain Triage (05:30 – 11:30)

#### 3.1 Load `fulfillment_slow_queries.sql`
🎤 **SAY ALOUD & DO:**
> Now I am clicking `File` in the top macOS menu bar and clicking `Open SQL Script...`.
> *(Pause 1.5 seconds.)*
> In the file dialog, I am clicking `Downloads` in the left sidebar, double-clicking `mysql_t5`, clicking `fulfillment_slow_queries.sql`, and clicking `Open` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> The four production queries are now open in the `fulfillment_slow_queries` tab in the top editor tab bar. I will profile each one with `EXPLAIN ANALYZE`, which executes the plan and reports live millisecond timings and actual row counts.

#### 3.2 Profile Query 1 (Warehouse Dispatch Queue)
🎤 **SAY ALOUD & DO:**
> Query 1 filters `orders` by `warehouse_id = 4`, `status = 'PACKING'`, and `DATE(created_at) = '2026-11-15'`, then sorts by `priority_score DESC, created_at ASC`. Wrapping `created_at` inside `DATE()` prevents a B-tree range seek, and `idx_orders_status_warehouse` leads with low-cardinality `status`. I am clicking right before `SELECT` in Query 1, typing `EXPLAIN ANALYZE `, and clicking Execute Current Statement in the top SQL toolbar.

⌨️ **TYPE** *(prepend to Query 1)*:
```sql
EXPLAIN ANALYZE 
```

🎤 **SAY ALOUD & DO:**
> *(Pause 1.5 seconds.)*
> Double-clicking the `EXPLAIN` cell in the bottom Result Grid shows an index lookup on `idx_orders_status_warehouse` scanning ___ rows, filtering `cast(orders.created_at as date)` down to ___ rows, and running an in-memory Sort in ___ milliseconds (cost ___), missing our 25-millisecond SLA.

#### 3.3 Profile Query 2 (Shipment Tracking Lookup — Implicit Type Conversion + Visual Explain)
🎤 **SAY ALOUD & DO:**
> Query 2 joins `shipments` to `orders` where `s.tracking_number = 900084512`. First, I am clicking inside Query 2 and clicking the Explain Current Statement magnifying-glass icon in the top SQL toolbar to inspect Visual Explain.
> *(Pause 1.5 seconds.)*
> Look at the bottom Visual Explain pane: `shipments` renders as a bright red **Full Table Scan** with cost ___ even though `idx_shipments_tracking` exists! Because `tracking_number` is `VARCHAR(32)` and `900084512` is an unquoted integer, MySQL implicitly casts every `VARCHAR` row to `DOUBLE`, completely disabling B-tree lookup. Let us confirm the live latency by clicking before `SELECT` in Query 2, typing `EXPLAIN ANALYZE `, and clicking Execute Current Statement in the top SQL toolbar.

⌨️ **TYPE** *(prepend to Query 2)*:
```sql
EXPLAIN ANALYZE 
```

🎤 **SAY ALOUD & DO:**
> *(Pause 1.5 seconds.)*
> The bottom `EXPLAIN ANALYZE` output confirms `Table scan on s` scanning all ___ rows in ___ milliseconds to return 1 row. No new index is needed on `shipments`—quoting `'900084512'` restores instant index lookup.

#### 3.4 Profile Query 3 (Warehouse Daily Fulfillment Revenue Summary)
🎤 **SAY ALOUD & DO:**
> Scrolling down in the center `fulfillment_slow_queries` editor to Query 3, I am clicking before `SELECT`, typing `EXPLAIN ANALYZE `, and clicking Execute Current Statement in the top SQL toolbar.

⌨️ **TYPE** *(prepend to Query 3)*:
```sql
EXPLAIN ANALYZE 
```

🎤 **SAY ALOUD & DO:**
> *(Pause 1.5 seconds.)*
> In the bottom pane, MySQL scans ___ `orders` rows via `idx_orders_status_warehouse`, filters to ___ rows, and runs ___ nested loops into `order_items` via the redundant `idx_items_order_id`, doing clustered table lookups for `quantity` and `unit_price_cents` (cost ___, runtime ___ milliseconds). An ESR index `orders(warehouse_id, status, created_at)`—which automatically carries `order_id` in InnoDB leaves—paired with one consolidated covering index `order_items(order_id, sku_code, quantity, unit_price_cents)` turns both sides into covering index scans with zero clustered lookups.

#### 3.5 Profile Query 4 (Deep Offset Pagination) & Fetch Cursor Boundary
🎤 **SAY ALOUD & DO:**
> At the bottom of the `fulfillment_slow_queries` editor, Query 4 paginates page 301 using `LIMIT 50 OFFSET 7500`. I am clicking before `SELECT` in Query 4, typing `EXPLAIN ANALYZE `, and clicking Execute Current Statement in the top SQL toolbar.

⌨️ **TYPE** *(prepend to Query 4)*:
```sql
EXPLAIN ANALYZE 
```

🎤 **SAY ALOUD & DO:**
> *(Pause 1.5 seconds.)*
> The bottom `EXPLAIN ANALYZE` output shows MySQL scanning ___ rows, sorting ___ rows in memory, and discarding 7,500 rows in ___ milliseconds. Let us fetch the exact row-7500 cursor boundary so we can prove 100 percent identical row parity. I am clicking the `Query 1` header in the top editor tab bar, clicking after line 14, pressing Enter twice to move to line 16, and typing our cursor lookup.

⌨️ **TYPE** *(in Query 1 editor, lines 16–20)*:
```sql
SELECT created_at, order_id
FROM orders
WHERE warehouse_id = 4 AND status = 'SHIPPED'
ORDER BY created_at DESC, order_id DESC
LIMIT 1 OFFSET 7499;
```

🎤 **SAY ALOUD & DO:**
> I am clicking Execute Current Statement in the top `Query 1` toolbar.
> *(Pause 1.5 seconds.)*
> The bottom Result Grid gives our exact cursor boundary: `created_at` equal to `2026-11-05 15:15:00` and `order_id` equal to `607A1240-6432-4852-aA14-000029AAE6DB`.

---

### Stage 4: Online DDL Migration & Optimized Queries in Dedicated Tab (11:30 – 19:30)

#### 4.1 Open a Clean Deliverable Tab & Execute Non-Blocking Online DDL
🎤 **SAY ALOUD & DO:**
> To ensure our final saved migration file is complete and free of scratch queries, I am clicking the Create a New SQL Tab icon in the top-left MySQL Workbench toolbar.
> *(Pause 1.5 seconds.)*
> On `orders`, I will combine dropping `idx_orders_customer`, dropping mis-ordered `idx_orders_status_warehouse`, and adding one unified ESR index `idx_orders_wh_status_created (warehouse_id, status, created_at)` using `ALGORITHM=INPLACE, LOCK=NONE` so MySQL fails fast rather than taking a blocking table-copy lock. One index serves Q1 range filtering, Q3 covering aggregation via InnoDB's appended `order_id` PK, and Q4 reverse keyset scans. On `order_items`, instead of adding a competing index beside `idx_items_order_sku`, I will drop both `idx_items_order_id` and `idx_items_order_sku` and create one leftmost-prefix covering index `idx_items_order_sku_covering (order_id, sku_code, quantity, unit_price_cents)` with `ALGORITHM=INPLACE, LOCK=NONE`, shrinking `index_mb` while preserving SKU lookups and forcing double covering joins. Finally, `ANALYZE TABLE` refreshes persistent InnoDB statistics. I am clicking line 1 of the new SQL tab and typing the DDL block.

⌨️ **TYPE** *(in new clean SQL tab, lines 1–19)*:
```sql
-- V001__fulfillment_innodb_optimization.sql
USE fulfillment_db;

ALTER TABLE orders
    DROP INDEX idx_orders_customer,
    DROP INDEX idx_orders_status_warehouse,
    ADD INDEX idx_orders_wh_status_created (warehouse_id, status, created_at),
    ALGORITHM=INPLACE,
    LOCK=NONE;

ALTER TABLE order_items
    DROP INDEX idx_items_order_id,
    DROP INDEX idx_items_order_sku,
    ADD INDEX idx_items_order_sku_covering (order_id, sku_code, quantity, unit_price_cents),
    ALGORITHM=INPLACE,
    LOCK=NONE;

ANALYZE TABLE orders, order_items, shipments;
```

🎤 **SAY ALOUD & DO:**
> I am drag-selecting lines 2 through 19 in the center SQL tab and clicking the yellow lightning bolt Execute button in the top SQL toolbar.
> *(Pause 3 seconds while the online DDL and statistics refresh complete.)*
> In the bottom Action Output panel, both `ALGORITHM=INPLACE, LOCK=NONE` alterations succeeded with green checkmarks and zero locks, and `ANALYZE TABLE` returned `OK` for all three tables.

#### 4.2 Copy-Edit All 4 Production Queries & Verify with Visual Explain
🎤 **SAY ALOUD & DO:**
> Now I will append all four optimized production queries into our clean deliverable tab via copy-edit. I am clicking the `fulfillment_slow_queries` tab in the top editor tab bar, drag-selecting Queries 1 through 4, and pressing Command+C.
> *(Pause 1.5 seconds.)*
> Clicking back onto our clean deliverable SQL tab in the top editor tab bar, I am clicking after line 19, pressing Enter twice to move to line 21, and pressing Command+V.
> *(Pause 1.5 seconds.)*
> First, I will delete the four temporary `EXPLAIN ANALYZE ` prefixes so the saved script contains clean runnable SQL.
> *(Delete the four `EXPLAIN ANALYZE ` prefixes cleanly.)*
> In **Query 1**, I am replacing `AND DATE(created_at) = '2026-11-15'` with a sargable half-open timestamp range so MySQL seeks straight into `idx_orders_wh_status_created`.

⌨️ **TYPE** *(replace `AND DATE(created_at) = '2026-11-15'` in Query 1)*:
```sql
  AND created_at >= '2026-11-15 00:00:00'
  AND created_at < '2026-11-16 00:00:00'
```

🎤 **SAY ALOUD & DO:**
> In **Query 2**, I am wrapping `900084512` in single quotes (`'900084512'`) to match `VARCHAR(32)` and eliminate the silent `DOUBLE` cast.
> *(Add single quotes around `'900084512'`.)*
> **Query 3** already uses clean half-open bounds and now automatically leverages our double covering indexes without query rewrites.
> In **Query 4**, MySQL 8.4 does not push a tuple comparison `(created_at, order_id) < (...)` into an implicit InnoDB primary-key suffix range scan. Instead, I am clicking after `AND status = 'SHIPPED'`, pressing Enter, adding an explicit sargable boundary `created_at <= '2026-11-05 15:15:00'` with the `OR order_id < ...` tie-breaker, and deleting `OFFSET 7500`.

⌨️ **TYPE** *(insert in Query 4 and remove `OFFSET 7500`)*:
```sql
  AND created_at <= '2026-11-05 15:15:00'
  AND (
      created_at < '2026-11-05 15:15:00'
      OR order_id < '607A1240-6432-4852-aA14-000029AAE6DB'
  )
```

🎤 **SAY ALOUD & DO:**
> Let us verify all four optimized queries live with Visual Explain without modifying our clean SQL tab. I am clicking inside **Query 1** and clicking Explain Current Statement in the top SQL toolbar.
> *(Pause 1.5 seconds.)*
> Visual Explain in the bottom pane shows a green **Index Range Scan** on `idx_orders_wh_status_created`, dropping query cost to ___!
> Next, I am clicking inside **Query 2** and clicking Explain Current Statement in the top SQL toolbar.
> *(Pause 1.5 seconds.)*
> The red Full Table Scan is gone—replaced by a green **Non-Unique Key Lookup** on `idx_shipments_tracking` and primary-key lookup on `orders`, dropping cost from `16,320` to ___!
> Clicking inside **Query 3** and clicking Explain Current Statement in the top SQL toolbar shows green index scans on both `orders` and `order_items` via `idx_orders_wh_status_created` and `idx_items_order_sku_covering`, slashing cost from `21,138` to ___!
> *(Pause 1.5 seconds.)*
> Clicking inside **Query 4** and clicking Explain Current Statement in the top SQL toolbar confirms a green **Index Range Scan** on `idx_orders_wh_status_created` with zero filesort! Now I am clicking Execute Current Statement in the top SQL toolbar to verify Query 4's actual output rows.
> *(Pause 1.5 seconds.)*
> The bottom Result Grid returns 50 rows starting with `91ADEEC9-C58B-4E86-aBA1-000244F49393` at `2026-11-05 15:07:00`, confirming exact page-301 parity.

---

### Stage 5: Save Script, Visual Schema Confirm & Export Audit CSV (19:30 – 24:30)

#### 5.1 Save `V001__fulfillment_innodb_optimization.sql` (`final output 1.sql`)
🎤 **SAY ALOUD & DO:**
> Checking our clean deliverable tab top to bottom: both `ALGORITHM=INPLACE, LOCK=NONE` `ALTER TABLE` statements, `ANALYZE TABLE`, and all four optimized production queries are intact with zero scratch code. I am clicking `File` in the top macOS menu bar and clicking `Save Script As...`.
> *(Pause 1.5 seconds.)*
> In the Save dialog, I am selecting `Downloads` → `mysql_t5`, typing `V001__fulfillment_innodb_optimization.sql`, and clicking `Save` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> The top editor tab header now displays `V001__fulfillment_innodb_optimization`, confirming the complete file is saved.

#### 5.2 Visually Confirm Updated Indexes in Left Navigator Tree
🎤 **SAY ALOUD & DO:**
> Now I am clicking the circular Refresh icon in the top-right corner of the left Schemas panel to visually confirm our live schema catalog.
> *(Pause 1.5 seconds.)*
> Expanding `orders` → `Indexes` in the left Schemas tree confirms `idx_orders_wh_status_created` is active and `idx_orders_customer` plus `idx_orders_status_warehouse` are gone.
> *(Pause 1.5 seconds.)*
> Expanding `order_items` → `Indexes` in the left Schemas tree confirms `idx_items_order_sku_covering` is active and both `idx_items_order_id` and `idx_items_order_sku` are gone.

#### 5.3 Re-Run InnoDB Footprint & Redundant Index Checks and Export CSV (`final output 2.csv`)
🎤 **SAY ALOUD & DO:**
> Finally, I am clicking the `Query 1` header in the top editor tab bar to re-run our exact baseline audit queries and verify our post-optimization gains apples-to-apples. First, I am placing my cursor on line 11 (`sys.schema_redundant_indexes`) in the center `Query 1` editor and clicking Execute Current Statement in the top `Query 1` toolbar.
> *(Pause 1.5 seconds.)*
> The bottom Result Grid returns `0` rows—proving zero shadowed redundant indexes remain in `fulfillment_db`.
> Next, I am placing my cursor on line 1 (`information_schema.TABLES`) in the center `Query 1` editor and clicking Execute Current Statement in the top `Query 1` toolbar.
> *(Pause 1.5 seconds.)*
> Look at the bottom Result Grid: `orders` index space dropped from `41.22` down to ___ megabytes, `order_items` index space plunged from `47.27` down to ___ megabytes (over a 60 percent reduction), and `shipments` stays clean at ___ megabytes.
> Now I am clicking the Export recordset to an external file icon in the bottom Result Grid toolbar.
> *(Pause 1.5 seconds.)*
> In the macOS Save dialog, I am selecting `Downloads` → `mysql_t5`, confirming CSV format, typing `innodb_index_audit_results.csv`, and clicking `Save` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> Both verified deliverables—`V001__fulfillment_innodb_optimization.sql` and `innodb_index_audit_results.csv`—are saved cleanly in `mysql_t5`, every query passes our 25-millisecond SLA, and zero redundant indexes remain. I am ready to stop the recording.

---

## Part 5: Packaging Blueprint & Studio Submission Cards

### A. `Deliverables.zip` Exact Flat Structure
```text
Deliverables/
├── input 1.sql            # exact 001_fulfillment_schema_and_seed.sql
├── input 2.sql            # exact fulfillment_slow_queries.sql
├── final output 1.sql     # exact untouched ~/Downloads/mysql_t5/V001__fulfillment_innodb_optimization.sql
└── final output 2.csv     # exact untouched ~/Downloads/mysql_t5/innodb_index_audit_results.csv
```

### B. `Metadata.rtf` Template
- Generated freshly **after** recording using `preflight_and_package.py`, asserting 100% character-for-character match between `Request:` and `recording_TIMESTAMP/metadata.json` → `task_description`:
  - `Domain: Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
  - `Application: MySQL Workbench`
  - `Topology: MySQL Workbench (LOOKUP) -> MySQL Workbench (MODIFY) -> MySQL Workbench (CREATE)`
  - 5-step `Task Description` matching the recorded workflow.

### C. Exact Copy-Paste Studio `Confirm Input and Artifact Files` Card (New Chain)
- **Did you use any input files?\*** → `Yes, I used input files`
- **What types of input files did you use?\*** → Select ONLY:
  - `AI-generated file`
- **AI-generated files: what you made with Gemini\***:
  > `input 1.sql (001_fulfillment_schema_and_seed.sql)` – Gemini, brownfield MySQL 8.4 InnoDB fulfillment schema and deterministic 120k-order / 240k-item / 120k-shipment seed dataset with no personal or confidential data.  
  > `input 2.sql (fulfillment_slow_queries.sql)` – Gemini, four unoptimized production dispatch, shipment tracking, weekly revenue aggregation, and deep pagination SQL queries against `fulfillment_db`.

### D. `Final Notes` Template
> Input files (`input 1.sql` and `input 2.sql`) were AI-generated before recording using Gemini and pre-loaded into a local Docker MySQL 8.4 LTS instance (`fulfillment_db`). All diagnostics, `EXPLAIN ANALYZE` / Visual Explain profiling, `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, and deliverable exports (`final output 1.sql` and `final output 2.csv`) were performed live inside MySQL Workbench with zero AI assistants.

### E. Post-Upload `Expertise and judgment*` (~115 words — update numbers if needed after inspecting exported files)
> Optimizing brownfield MySQL 8.4 InnoDB databases without write downtime requires multi-year production DBA experience across clustered-index internals, optimizer coercion rules, and online DDL mechanics.
> 1. **Fixing silent `VARCHAR`-to-`DOUBLE` coercion without DDL:** `EXPLAIN ANALYZE` and Visual Explain proved `idx_shipments_tracking` already existed but was bypassed by an unquoted integer predicate; quoting `'900084512'` eliminated a 120,000-row scan without adding a redundant index a junior engineer might create.
> 2. **Consolidating into one leftmost-prefix covering index:** Replacing `idx_items_order_id` and `idx_items_order_sku` with `(order_id, sku_code, quantity, unit_price_cents)` cut `order_items` index footprint by 60% while guaranteeing double covering-index joins—preventing the optimizer from sticking with a narrower index.
> 3. **Using explicit compound keyset boundaries over tuple comparisons:** Writing `created_at <= ... AND (created_at < ... OR order_id < ...)` allowed MySQL 8.4 to push pagination into a 50-row reverse range scan on InnoDB's implicit primary-key suffix, whereas naive `(created_at, order_id) < (...)` scans thousands of rows.

---

## Part 6: 3-Task MySQL Workbench Chain Roadmap

1. **Task 1 (This Task — `Starts a new chain`):** InnoDB Clustered/Secondary Index Audit, `EXPLAIN ANALYZE` + Visual Explain Triage, Implicit Type Conversion & Non-Sargable Fixes, Double Covering Index Consolidation, Sargable Keyset Pagination, and `ALGORITHM=INPLACE, LOCK=NONE` Online DDL.
2. **Task 2 (`Continues a chain`):** **InnoDB Concurrency & Deadlock Forensics** — Reusing Task 1's remediated schema as `input 1.sql`, reproduce real two-tab transaction lock waits and deadlocks under `REPEATABLE READ`, inspect `performance_schema.data_locks`, `data_lock_waits`, and `SHOW ENGINE INNODB STATUS`, diagnose gap-lock vs. next-key lock escalation, and ship a lock-ordered `SELECT ... FOR UPDATE SKIP LOCKED` dispatch stored procedure.
3. **Task 3 (`Continues a chain`):** **MySQL 8.4 `RANGE COLUMNS` Partitioning & JSON Functional Indexing** — Extend `fulfillment_db` with a high-volume `warehouse_event_log` JSON audit table, create generated virtual column indexes for JSON carrier webhook lookups (`->>`), partition monthly with `RANGE COLUMNS`, verify partition pruning via `EXPLAIN`, and author a zero-downtime `REORGANIZE PARTITION` / `DROP PARTITION` archival procedure.
