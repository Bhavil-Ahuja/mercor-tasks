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
> Audit and remediate severe read latency and secondary index bloat in a live brownfield MySQL 8.4 InnoDB order fulfillment database (`fulfillment_db`: 120,000 orders, 240,000 order items, and 120,000 shipments) exclusively inside **MySQL Workbench**. Starting from an existing legacy schema script and four slow production dispatch and tracking queries, inspect InnoDB storage ratios in `information_schema.TABLES` and shadowed indexes in `sys.schema_redundant_indexes`, profile all four queries with `EXPLAIN ANALYZE` and Visual Explain, diagnose non-sargable date wrapping, silent `VARCHAR`-to-`DOUBLE` implicit type conversion, clustered-index lookup overhead, and deep `OFFSET` sorting, execute non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, and export a verified migration SQL file (`V001__fulfillment_innodb_optimization.sql`) plus a reusable InnoDB audit and verification SQL script (`V002__innodb_audit_and_verification_queries.sql`).

### Describe Apps*
> **MySQL Workbench** (solo application, connected to a local Docker MySQL 8.4 LTS InnoDB instance on `127.0.0.1:3306`; zero AI assistants). Used across the full lookup, diagnostic profiling (`EXPLAIN ANALYZE` and Visual Explain), online DDL modification, and deliverable export lifecycle.

### Select Chain*
- **Option:** `Starts a new chain`

### Starting input*
> I start from two unfinished brownfield database artifacts prepared before recording with Gemini (no personal or confidential information): `001_fulfillment_schema_and_seed.sql` (an existing MySQL 8.4 InnoDB fulfillment schema with `CHAR(36)` UUID primary keys, mis-ordered composite indexes, and shadowed redundant indexes pre-loaded into Docker) and `fulfillment_slow_queries.sql` (four unoptimized dispatch, tracking, aggregation, and pagination queries extracted from production slow-query telemetry). This messy legacy baseline is the right starting point because the performance bottlenecks span storage-engine architecture, silent type coercion, and MySQL optimizer quirks rather than trivial missing-index cases, requiring systematic live profiling and non-blocking online DDL to fix safely.

### Chain vision*
> Follow-up tasks in this MySQL Workbench chain can branch into (2) live two-session InnoDB deadlock and gap-lock forensics using `performance_schema.data_locks`, `data_lock_waits`, and `SHOW ENGINE INNODB STATUS` to eliminate concurrency stalls under `REPEATABLE READ`, and (3) MySQL 8.4 `RANGE COLUMNS` table partitioning, generated virtual column indexing for JSON event payloads, and zero-downtime historical partition rotation.

### Expertise 1 of 3: What your main app builds*
> Inside MySQL Workbench, I author and execute live non-blocking InnoDB online DDL (`ALTER TABLE ... ALGORITHM=INPLACE, LOCK=NONE` plus `ANALYZE TABLE`) to drop shadowed and mis-ordered indexes and build an ESR composite index (`idx_orders_wh_status_created`) and a consolidated covering index (`idx_items_order_sku_covering`), substantially rewrite four slow production SQL queries (half-open date range, typed string literal, double covering-index join, and explicit reverse keyset pagination), verify every plan live with `Explain Analyze` and `Visual Explain Analyze`, and save two clean deliverables (`V001__fulfillment_innodb_optimization.sql` and `V002__innodb_audit_and_verification_queries.sql`).

### Expertise 2 of 3: The hard part*
> The single hardest sub-problem is designing minimal InnoDB secondary indexes and query predicates that work with MySQL 8.4's clustered-index optimizer limits rather than being silently ignored—specifically, because InnoDB appends the `CHAR(36)` primary key (`order_id`) to every secondary index leaf implicitly, MySQL 8.4 refuses to push standard row-constructor cursor predicates like `(created_at, order_id) < (c, id)` into a B-tree range scan and instead scans thousands of rows in reverse unless the pagination boundary is decomposed into an explicit sargable inequality (`created_at <= ... AND (created_at < ... OR order_id < ...)`).

### Expertise 3 of 3: What a model would get wrong*
> Given only the request, a strong AI model would typically add a separate covering index on `order_items` while keeping `idx_items_order_sku` (causing MySQL 8.4 to keep choosing the narrower index and inflating InnoDB `index_mb` further) and rewrite Query 4 with standard tuple keyset pagination `(created_at, order_id) < (...)` (which fails to push into the InnoDB range scan). My recording gets both right by verifying plans live with `Explain Analyze`, consolidating `order_items` into one leftmost-prefix covering index `(order_id, sku_code, quantity, unit_price_cents)` that cuts `order_items` index space by over 60% while guaranteeing a double covering-index join, and writing an explicit compound range boundary that drops Query 4 to a 50-row reverse index range scan with verified row parity.

### Anticipated judgment calls*
> 1. **Replacing vs. adding indexes on `order_items`:** Rather than keeping `idx_items_order_sku (order_id, sku_code)` alongside a separate covering index (which inflates `index_mb` and can cause MySQL 8.4 to keep picking the narrower index), consolidate both into one leftmost-prefix covering index `(order_id, sku_code, quantity, unit_price_cents)` so existing SKU lookups remain covered while revenue aggregations become 100% covering.
> 2. **Fixing Query 2 with SQL type discipline instead of adding an index:** Recognizing from `EXPLAIN ANALYZE` that `idx_shipments_tracking` already exists and is being bypassed solely due to `VARCHAR`-to-`DOUBLE` implicit casting—preventing unnecessary duplicate DDL.
> 3. **Using explicit compound keyset predicates over tuple comparisons:** Avoiding `(created_at, order_id) < (c, id)` on Query 4 because MySQL 8.4 does not push tuple inequalities against an implicit InnoDB PK suffix into the range optimizer, and instead writing an explicit `created_at <= ... AND (created_at < ... OR order_id < ...)` boundary to achieve a 50-row reverse index range scan.
> 4. **Reusing one ESR index across three distinct workloads:** Designing `idx_orders_wh_status_created (warehouse_id, status, created_at)` to serve Q1's dispatch range filter, Q3's covering aggregation (via InnoDB's appended `order_id` PK), and Q4's reverse-ordered cursor pagination simultaneously, avoiding write-amplifying index proliferation.

### Workflow 1 of 4: Phases*
> **Phase 1 — InnoDB Storage & Live Execution Triage:** Audit `information_schema.TABLES` and `sys.schema_redundant_indexes` to map secondary index bloat and shadowed indexes, then profile all four production queries via `Explain Analyze` and `Visual Explain Analyze` to isolate each root cause (non-sargable `DATE()`, silent `VARCHAR`-to-`DOUBLE` casting, clustered-index lookup loops, and deep `OFFSET 7500` sorting) and extract the exact row-7500 cursor boundary.  
> **Phase 2 — Non-Blocking Online DDL Consolidation:** Using Phase 1's index catalog and access-path findings, author and execute consolidated `ALGORITHM=INPLACE, LOCK=NONE` `ALTER TABLE` statements (dropping shadowed/mis-ordered indexes and building `idx_orders_wh_status_created` plus leftmost-prefix covering `idx_items_order_sku_covering`) followed by `ANALYZE TABLE` to refresh InnoDB persistent statistics.  
> **Phase 3 — Targeted SQL Rewrites, Live Plan Proof & Reconciliation:** Apply Phase 1's cursor boundary and Phase 2's new indexes to rewrite the four queries (half-open timestamp range, quoted string literal, double covering-index join, and explicit compound keyset pagination), re-measure every plan with `Explain Analyze` / `Visual Explain Analyze`, verify 50-row page-301 parity, and re-audit `information_schema.TABLES` + `sys.schema_redundant_indexes` to prove both latency and storage gains.

### Workflow 2 of 4: What gets harder*
> Two real constraints conflict mid-task: first, we need to shrink `order_items` and `orders` secondary index footprint (already >2x table data because InnoDB appends the `CHAR(36)` UUID primary key to every secondary leaf) while accelerating three different query patterns—adding separate single-purpose indexes worsens storage bloat and causes MySQL 8.4 to keep picking the narrower `idx_items_order_sku` over a separate covering index. Second, replacing `OFFSET 7500` on Query 4 hits a MySQL 8.4 optimizer limit: standard tuple cursor syntax `(created_at, order_id) < (c, id)` is not pushed into a reverse B-tree range scan against an implicit InnoDB PK suffix, requiring an explicit compound range boundary (`created_at <= ... AND (created_at < ... OR order_id < ...)`) instead.

### Workflow 3 of 4: The main decision and how you prove it*
> The core decision is choosing **zero-downtime index consolidation plus type-safe/sargable SQL rewrites** over blindly adding new indexes or running table-copy DDL—specifically: fixing Query 2 purely via string quoting without adding any index on `shipments`, consolidating `orders` onto one unified ESR index `(warehouse_id, status, created_at)` and `order_items` onto one leftmost-prefix covering index `(order_id, sku_code, quantity, unit_price_cents)` using `ALGORITHM=INPLACE, LOCK=NONE`, and rewriting Query 4 with an explicit compound keyset boundary. The recording proves this live against hard measurable limits: every query must beat the **< 25 ms p99 SLA** in `Explain Analyze` / `Visual Explain Analyze` (eliminating Query 2's 120,000-row Full Table Scan and dropping Query 4 to 50 rows with exact row-for-row page-301 parity), **`sys.schema_redundant_indexes` must drop to `0` rows**, and **`information_schema.TABLES` must show net `index_mb` reduction** on both `orders` and `order_items` after `ANALYZE TABLE`.

### Workflow 4 of 4: Changes to your files*
> Starting from the legacy schema (`001_fulfillment_schema_and_seed.sql`) and four unoptimized slow queries (`fulfillment_slow_queries.sql`), the work produces two substantial new deliverables: (1) `V001__fulfillment_innodb_optimization.sql`, combining multi-operation online DDL (`DROP INDEX` + `ADD INDEX` with `ALGORITHM=INPLACE, LOCK=NONE` across `orders` and `order_items`), `ANALYZE TABLE`, and structural rewrites of the production workload (converting `DATE()` to half-open ranges, fixing silent `VARCHAR`-to-`DOUBLE` coercion, enabling a double covering-index join, and replacing `OFFSET 7500` with explicit reverse keyset pagination); and (2) `V002__innodb_audit_and_verification_queries.sql`, a reusable InnoDB storage-ratio, redundant-index, and cursor-boundary verification runbook embedding the live post-optimization `Run (Results as Text)` audit table proving the >60% `order_items` index reduction and zero redundant indexes.

### Your input files*
- `input 1.sql` (`001_fulfillment_schema_and_seed.sql`) — Brownfield MySQL 8.4 InnoDB schema & 120k/240k/120k seed (pre-loaded into Docker)
- `input 2.sql` (`fulfillment_slow_queries.sql`) — Four unoptimized production dispatch, tracking, revenue, and pagination queries

### Your final output files*
- `final output 1.sql` (`V001__fulfillment_innodb_optimization.sql`) — Complete online DDL migration (`ALGORITHM=INPLACE, LOCK=NONE`) + all 4 optimized production queries
- `final output 2.sql` (`V002__innodb_audit_and_verification_queries.sql`) — Reusable InnoDB storage footprint (`information_schema.TABLES`), shadowed redundant index (`sys.schema_redundant_indexes`), and keyset cursor verification SQL script

---

## Part 2: Gemini Prompt for Head-Start Input Files

Use this exact prompt in Gemini before recording if you need to document or regenerate the head-start input files:

> Create two realistic brownfield MySQL 8.4 LTS (InnoDB) SQL files for an e-commerce order fulfillment database (`fulfillment_db`) with **zero comments hinting at performance bugs, anti-patterns, or solutions**:
> 1. `001_fulfillment_schema_and_seed.sql`: Creates `orders` (`order_id CHAR(36) PRIMARY KEY`, `customer_id`, `warehouse_id`, `status`, `priority_score`, `total_cents`, `created_at`, `updated_at`, with indexes `idx_orders_status_warehouse (status, warehouse_id)`, `idx_orders_created_at (created_at)`, `idx_orders_customer (customer_id)`, `idx_orders_customer_dup (customer_id, created_at)`), `order_items` (`item_id BIGINT AUTO_INCREMENT PRIMARY KEY`, `order_id CHAR(36)`, `sku_code`, `quantity`, `unit_price_cents`, `warehouse_bin`, with indexes `idx_items_order_id (order_id)` and `idx_items_order_sku (order_id, sku_code)`), and `shipments` (`shipment_id BIGINT AUTO_INCREMENT PRIMARY KEY`, `order_id CHAR(36)`, `carrier_code`, `tracking_number VARCHAR(32)`, `shipped_at`, `delivery_status`, with indexes `idx_shipments_order (order_id)` and `idx_shipments_tracking (tracking_number)`). Seed 120,000 deterministic orders, 240,000 order items, and 120,000 shipments using MySQL 8.4 recursive CTEs and grant `PROCESS, SELECT ON *.*` plus `ALL PRIVILEGES ON fulfillment_db.*` to `ops_admin`.
> 2. `fulfillment_slow_queries.sql`: Four production API queries labeled neutrally (`-- Query 1` through `-- Query 4`) with a `< 25 ms p99` SLA comment: (Q1) warehouse packing queue filtering `DATE(created_at) = '2026-11-15'` sorted by `priority_score DESC, created_at ASC LIMIT 50`, (Q2) shipment tracking lookup using unquoted numeric literal `WHERE s.tracking_number = 900084512` joined to `orders`, (Q3) weekly warehouse shipped revenue aggregation joining `orders` and `order_items`, and (Q4) deep order history pagination using `ORDER BY created_at DESC, order_id DESC LIMIT 50 OFFSET 7500`.

---

## Part 3: MySQL Workbench Installation, First-Time Setup & Pre-Recording Checklist

### A. One-Time Installation on Your Mac (Apple Silicon)
1. Install **MySQL Workbench 26.10.0** via Homebrew in Terminal (free, official Oracle macOS build, zero AI assistants):
   ```bash
   brew install --cask mysqlworkbench
   ```
2. Launch **MySQL Workbench** once from `/Applications/MySQL Workbench.app` (click **Open** if macOS prompts on first launch).
3. Create your saved local server connection (click **`+`** to open **Database Connection Configuration**):
   - **Caption:** `Local Fulfillment MySQL` (neutral — no Dawn/Mercor!)
   - **Description:** `Local MySQL 8.4 fulfillment database`
   - **Connection Method:** `mysql` (standard TCP/IP)
   - **User Name:** `ops_admin`
   - **Host Name or IP Address:** `127.0.0.1` | **Port:** `3306`
   - **Default Schema:** `fulfillment_db`
   - Under **Authentication → Factor 1 (`password`)**: click **Store Password** → enter `dev_password`
   - Click **Test Connection** (bottom-left) → verify green success → click **OK** (bottom-right).
4. **Before recording:** Close any open connection/SQL tabs (`File → Close Connection`) so MySQL Workbench sits on its clean **Home screen** with zero open SQL tabs.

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
    > Audit and optimize slow production dispatch and tracking queries in MySQL Workbench against a live MySQL 8.4 InnoDB fulfillment database (`fulfillment_db`) using the existing schema (`001_fulfillment_schema_and_seed.sql`) and slow query workload (`fulfillment_slow_queries.sql`). Diagnose InnoDB secondary index bloat, shadowed redundant indexes, non-sargable date filters, implicit string-to-number type conversions, clustered-index lookup overhead, and deep offset sorting using `Explain Analyze` and `Visual Explain Analyze`. Execute non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, verify query latency improvements and result parity live, and save the remediated SQL migration (`V001__fulfillment_innodb_optimization.sql`) and reusable InnoDB verification script (`V002__innodb_audit_and_verification_queries.sql`).
- [ ] **MySQL Workbench Window:** Open in its own separate clean window (behind or ready to bring forward cleanly; **not** full-screen; sitting on the **Welcome Home screen** with zero pre-opened SQL tabs!).
- [ ] **Clean Isolated Local Folder:** `/Users/blackbox/Downloads/mysql_t5/` contains **ONLY** `001_fulfillment_schema_and_seed.sql` and `fulfillment_slow_queries.sql` (zero old outputs).
- [ ] **Click Pacing Reminder:** Pause **~1.5 seconds** after EVERY click before your next click, key press, or scroll! Wait **2 full seconds** between repeat executions. Never stay silent for `>= 15 s`.

---

## Part 4: Self-Sufficient Real-Time Recording Script (MySQL Workbench 26.10.0 | Target: 28–33 min | Typing: ~25%)

> [!IMPORTANT]
> **How to read the script in real time (MySQL Workbench 26.10.0 UI):**
> - Every action specifies **what** element you interact with, **where** it sits on screen, **why** you are doing it, and **how** you perform it — zero hidden action lists.
> - Every `⌨️ TYPE` block sits directly beneath the spoken explanation of what it does and why. Pause briefly to type the block cleanly, then resume speaking.
> - Replace every `___` blank with the exact live number shown on your screen — never guess or say a mismatched value.

---

### Stage 1: Intro & Clean Connection (00:00 – 02:30)

#### 1.1 Opening Summary (Goal Doc visible side-by-side with TaskRecorder at `00:00`)
🎤 **SAY ALOUD & DO:**
> Today I am auditing and optimizing a slow production MySQL 8.4 InnoDB order fulfillment database inside MySQL Workbench. Our dispatch and shipment tracking endpoints are missing our 25-millisecond p99 SLA, and we have the legacy schema plus four slow production queries stored locally in `mysql_t5`. My plan is to inspect InnoDB clustered-index and secondary-index storage ratios plus shadowed redundant indexes, profile all four queries live using `Explain Analyze` and `Visual Explain Analyze`, execute non-blocking `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations without taking write downtime, rewrite all four queries for optimal B-tree access with verified row parity, and save both our remediated SQL migration and our reusable InnoDB verification script.

#### 1.2 Open MySQL Workbench & Connect to `fulfillment_db`
🎤 **SAY ALOUD & DO:**
> First, I am clicking the MySQL Workbench icon in the macOS Dock to bring our clean MySQL Workbench Home screen into focus so we start from zero pre-opened tabs.
> *(Pause 1.5 seconds.)*
> On the MySQL Workbench Home screen, I am clicking the `Local Fulfillment MySQL` connection card to open a live TCP session against `fulfillment_db` on `127.0.0.1:3306` as `ops_admin`.
> *(Pause 2 seconds while the empty `Untitled.sql` tab opens.)*
> In the left `SCHEMAS` sidebar, `fulfillment_db` is expanded; I am clicking the disclosure triangle next to `Tables` to verify our three production InnoDB tables—`order_items`, `orders`, and `shipments`—are present before running diagnostics.
> *(Pause 1.5 seconds.)*
> All three tables appear cleanly in the left `SCHEMAS` tree, and we have a single empty `Untitled.sql` editor tab in the center pane.

---

### Stage 2: InnoDB Storage Footprint & Redundant Index Audit (02:30 – 06:30)

#### 2.1 Audit InnoDB Data vs. Secondary Index Footprint
🎤 **SAY ALOUD & DO:**
> Before optimizing any query, I want to measure InnoDB data versus secondary index footprint in `information_schema.TABLES`. Because InnoDB stores table rows inside a clustered B+Tree keyed by the primary key, every secondary index leaf automatically appends the full `CHAR(36)` UUID primary key—so wide UUID primary keys and excess secondary indexes often inflate `index_length` past `data_length`. In the center `Untitled.sql` editor, I am clicking on line 1 to type a storage audit query selecting `table_rows` (InnoDB's persistent statistical row estimate) and applying `ROUND` on `data_length`, `index_length`, and their sum divided by `1024 * 1024` to convert raw bytes into megabytes, ordered by `total_mb` descending.

⌨️ **TYPE** *(in `Untitled.sql`, lines 1–9)*:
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
> I am clicking the blue `Run` button in the top-right toolbar to execute our baseline InnoDB storage footprint query.
> *(Pause 1.5 seconds.)*
> Looking at the bottom `Result #1` grid, `order_items` shows ___ megabytes of clustered data and ___ megabytes of secondary indexes, `orders` shows ___ megabytes of data and ___ megabytes of indexes—more than double the table data on both core tables—while `shipments` sits at ___ megabytes of data and ___ megabytes of indexes.

#### 2.2 Check Shadowed Redundant Indexes via `sys.schema_redundant_indexes`
🎤 **SAY ALOUD & DO:**
> Next, I want to check whether any of our secondary indexes are completely shadowed by a wider composite index sharing the exact same leftmost prefix. MySQL's `sys.schema_redundant_indexes` view inspects `information_schema.STATISTICS` to expose duplicate-prefix indexes burning InnoDB Buffer Pool pages and slowing down writes without improving reads. I am clicking after the semicolon on line 9 in the center `Untitled.sql` editor, pressing Enter twice to move to line 11, and typing the redundant index query.

⌨️ **TYPE** *(in `Untitled.sql`, lines 11–14)*:
```sql
SELECT table_name, redundant_index_name, redundant_index_columns,
       dominant_index_name, dominant_index_columns
FROM sys.schema_redundant_indexes
WHERE table_schema = 'fulfillment_db';
```

🎤 **SAY ALOUD & DO:**
> Leaving my cursor on line 11 in the center `Untitled.sql` editor, I am clicking the dropdown arrow on the right edge of the blue `Run` button in the top-right toolbar and clicking `Run Current Statement` so MySQL executes only our redundant-index check without re-running the storage query above.
> *(Pause 1.5 seconds.)*
> The bottom Result grid identifies two shadowed indexes: `idx_items_order_id` on `order_items` (`order_id`) is completely shadowed by `idx_items_order_sku` (`order_id, sku_code`), and `idx_orders_customer` on `orders` (`customer_id`) is completely shadowed by `idx_orders_customer_dup` (`customer_id, created_at`). Both can be dropped safely online.

---

### Stage 3: Baseline `Explain Analyze`, `Visual Explain Analyze` & Parity Capture (06:30 – 13:00)

#### 3.1 Load `fulfillment_slow_queries.sql`
🎤 **SAY ALOUD & DO:**
> Now I am clicking `File` in the top macOS menu bar and clicking `Open...` to load our four slow production queries into a separate editor tab without mixing them into our audit script.
> *(Pause 1.5 seconds.)*
> In the macOS file dialog, I am clicking `Downloads` in the left sidebar, double-clicking `mysql_t5`, clicking `fulfillment_slow_queries.sql`, and clicking `Open` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> All four slow queries are now open in the `fulfillment_slow_queries.sql` tab in the top editor tab bar. Using MySQL Workbench's built-in `Explain Analyze` and `Visual Explain Analyze` inside the top-right `Run` dropdown lets us measure actual execution milliseconds and row counts without editing our input file.

#### 3.2 Profile Query 1 (Warehouse Dispatch Queue)
🎤 **SAY ALOUD & DO:**
> Query 1 in the center `fulfillment_slow_queries.sql` editor fetches the top 50 `PACKING` orders for `warehouse_id = 4` on `2026-11-15`, sorted by `priority_score DESC, created_at ASC`. Wrapping `created_at` inside `DATE(created_at)` makes the predicate non-sargable—forcing MySQL to compute `DATE()` row-by-row instead of performing a B-tree range seek—and `idx_orders_status_warehouse` leads with low-cardinality `status` while omitting `created_at`. I am clicking inside Query 1 in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Explain Analyze` to measure actual iterator timings.
> *(Pause 1.5 seconds.)*
> Reading the bottom `Explain Analyze` output confirms an index lookup on `idx_orders_status_warehouse` scanning ___ rows, filtering `cast(orders.created_at as date)` down to ___ rows, and running an in-memory Sort in ___ milliseconds (cost ___), missing our 25-millisecond SLA.

#### 3.3 Profile Query 2 (Shipment Tracking Lookup — Implicit Type Coercion + Visual Explain Analyze)
🎤 **SAY ALOUD & DO:**
> Query 2 in the center editor joins `shipments` to `orders` on `order_id` where `s.tracking_number = 900084512`. I am clicking inside Query 2 in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Visual Explain Analyze` to inspect both the graphical access path and live runtime together.
> *(Pause 1.5 seconds.)*
> Look at the bottom `Visual Explain Analyze` diagram: `shipments` renders as a red **Full Table Scan** reading all ___ rows in ___ milliseconds (cost ___) even though `idx_shipments_tracking` already exists! Why? Because `tracking_number` is `VARCHAR(32)` while `900084512` is an unquoted integer; in MySQL, comparing a string column to a numeric literal forces implicit conversion of every `VARCHAR` value to `DOUBLE` floating-point, breaking string B-tree ordering and disabling index lookup. We need zero DDL on `shipments`—quoting `'900084512'` restores instant index lookup.

#### 3.4 Profile Query 3 (Warehouse Weekly Fulfillment Revenue Summary)
🎤 **SAY ALOUD & DO:**
> Scrolling down in the center `fulfillment_slow_queries.sql` editor to Query 3, we aggregate `COUNT(DISTINCT o.order_id)` and `SUM(oi.quantity * oi.unit_price_cents)` across a 7-day `SHIPPED` window for `warehouse_id = 4`. I am clicking inside Query 3 in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Explain Analyze` to measure join loops and clustered-index overhead.
> *(Pause 1.5 seconds.)*
> In the bottom pane, MySQL scans ___ `orders` rows via `idx_orders_status_warehouse`, filters by `created_at` down to ___ rows, and executes ___ nested-loop lookups into `order_items` using the shadowed `idx_items_order_id`, hitting clustered table pages on every match to fetch `quantity` and `unit_price_cents` (cost ___, runtime ___ milliseconds). Because InnoDB appends primary key `order_id` to every secondary index leaf automatically, an ESR index `orders(warehouse_id, status, created_at)` covers `o.order_id` for free, and consolidating `order_items` into one covering index `(order_id, sku_code, quantity, unit_price_cents)` eliminates clustered lookups on both tables.

#### 3.5 Profile Query 4 (Deep Offset Pagination), Capture Baseline Parity & Cursor Boundary
🎤 **SAY ALOUD & DO:**
> At the bottom of the center `fulfillment_slow_queries.sql` editor, Query 4 fetches page 301 of `SHIPPED` orders for `warehouse_id = 4` using `ORDER BY created_at DESC, order_id DESC LIMIT 50 OFFSET 7500`. Deep `OFFSET` scales linearly because InnoDB must scan, sort, and discard 7,500 rows before emitting row 7,501. I am clicking inside Query 4, opening the top-right `Run` dropdown, and clicking `Explain Analyze` to quantify the sort and discard cost.
> *(Pause 1.5 seconds.)*
> The bottom `Explain Analyze` output shows MySQL scanning ___ rows, sorting ___ rows in memory, and discarding 7,500 rows in ___ milliseconds. Now, with my cursor still inside Query 4, I am opening the top-right `Run` dropdown and clicking `Run Current Statement` so we record the exact first row of page 301 for live parity proof after our rewrite.
> *(Pause 1.5 seconds.)*
> In the bottom Result grid, baseline page 301 starts at row 1 with `order_id` `91ADEEC9-C58B-4E86-aBA1-000244F49393` and `created_at` `2026-11-05 15:07:00`. Next, to build an exact keyset cursor, we need the last row of page 300—zero-indexed `OFFSET 7499`. I am clicking the `Untitled.sql` header in the top editor tab bar, clicking after line 14 in the center editor, pressing Enter twice to move to line 16, and typing our cursor boundary query.

⌨️ **TYPE** *(in `Untitled.sql`, lines 16–20)*:
```sql
SELECT created_at, order_id
FROM orders
WHERE warehouse_id = 4 AND status = 'SHIPPED'
ORDER BY created_at DESC, order_id DESC
LIMIT 1 OFFSET 7499;
```

🎤 **SAY ALOUD & DO:**
> With my cursor on line 16 in `Untitled.sql`, I am clicking the dropdown arrow on the blue `Run` button in the top-right toolbar and clicking `Run Current Statement` to fetch our exact page-300 boundary cursor.
> *(Pause 1.5 seconds.)*
> The bottom Result grid gives our exact boundary: `created_at` equal to `2026-11-05 15:15:00` and `order_id` equal to `607A1240-6432-4852-aA14-000029AAE6DB`.

---

### Stage 4: Online DDL Consolidation & Optimized Queries in Dedicated Tab (13:00 – 22:00)

#### 4.1 Open a Clean Deliverable Tab & Execute Non-Blocking Online DDL
🎤 **SAY ALOUD & DO:**
> To keep our production deliverable cleanly isolated from scratch diagnostics, I am clicking the plus (`+`) button next to the blue `Run` button in the top-right toolbar to open a brand-new empty SQL tab.
> *(Pause 1.5 seconds.)*
> Let us review our InnoDB online DDL design before typing. Both `ALTER TABLE` statements explicitly require `ALGORITHM=INPLACE, LOCK=NONE`: InnoDB builds the new secondary B+Trees in place while logging concurrent DML into the online DDL row-log buffer and applying it at commit without blocking production writes—and fails fast rather than silently falling back to a blocking table copy. On `orders`, we drop shadowed `idx_orders_customer` and mis-ordered `idx_orders_status_warehouse`, and add one ESR index `idx_orders_wh_status_created (warehouse_id, status, created_at)` serving Query 1's date range, Query 3's covering aggregation via InnoDB's appended `order_id` PK, and Query 4's reverse cursor scan. On `order_items`, instead of adding a competing index beside `idx_items_order_sku`—which bloats `index_mb` and can tempt MySQL 8.4 into keeping the narrower index—we drop both `idx_items_order_id` and `idx_items_order_sku` and build one leftmost-prefix covering index `idx_items_order_sku_covering (order_id, sku_code, quantity, unit_price_cents)`. Finally, `ANALYZE TABLE` updates persistent InnoDB cardinality statistics in `mysql.innodb_index_stats` so the optimizer immediately adopts our new indexes. I am clicking line 1 in the center of the new clean SQL tab and typing the migration block.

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
> I am clicking the blue `Run` button in the top-right toolbar to execute our entire online DDL migration and `ANALYZE TABLE` refresh live.
> *(Pause 3 seconds while MySQL completes the online DDL and statistics refresh.)*
> Checking the bottom `Output` and Result tabs confirms both `ALGORITHM=INPLACE, LOCK=NONE` statements completed cleanly with zero locking errors, and `ANALYZE TABLE` returned `status: OK` for `orders`, `order_items`, and `shipments`.

#### 4.2 Copy-Edit All 4 Production Queries & Prove Every Plan Live
🎤 **SAY ALOUD & DO:**
> Next, I will append all four remediated queries below line 19 via copy-edit so our saved migration script contains the complete optimized workload. I am clicking the `fulfillment_slow_queries.sql` tab header in the top editor tab bar, drag-selecting Queries 1 through 4 in the center editor, and pressing Command+C to copy.
> *(Pause 1.5 seconds.)*
> Clicking back onto our new clean deliverable tab header in the top editor tab bar, I am clicking after line 19 in the center editor, pressing Enter twice to move to line 21, and pressing Command+V to paste.
> *(Pause 1.5 seconds.)*
> For **Query 1**, I am selecting the non-sargable `AND DATE(created_at) = '2026-11-15'` line inside Query 1 in the center editor and replacing it with an explicit half-open timestamp range (`>= '2026-11-15 00:00:00'` and `< '2026-11-16 00:00:00'`). A half-open range is cleaner than `BETWEEN` because it includes every microsecond of November 15 without midnight boundary overlap while unlocking direct B-tree range seeks on `idx_orders_wh_status_created`.

⌨️ **TYPE** *(replace `AND DATE(created_at) = '2026-11-15'` in Query 1)*:
```sql
  AND created_at >= '2026-11-15 00:00:00'
  AND created_at < '2026-11-16 00:00:00'
```

🎤 **SAY ALOUD & DO:**
> For **Query 2**, I am clicking on `900084512` inside Query 2's `WHERE` clause in the center editor and typing single quotes around `'900084512'` so the literal matches `VARCHAR(32)` and stops MySQL's silent `DOUBLE` cast.
> *(Type single quotes around `'900084512'`.)*
> **Query 3** already uses clean half-open date bounds, so our new `idx_orders_wh_status_created` and `idx_items_order_sku_covering` indexes automatically upgrade Query 3 into a double covering-index join without changing its SQL.
> For **Query 4**, MySQL 8.4 does not push a row-constructor tuple `(created_at, order_id) < (c, id)` into a B-tree range scan when `order_id` is only InnoDB's implicit primary-key suffix. Instead, I am clicking at the end of `AND status = 'SHIPPED'` inside Query 4 in the center editor, pressing Enter, typing an explicit sargable boundary `created_at <= '2026-11-05 15:15:00'` paired with the tie-breaker `(created_at < '2026-11-05 15:15:00' OR order_id < '607A1240-6432-4852-aA14-000029AAE6DB')`, and then deleting `OFFSET 7500` from the `LIMIT` line so MySQL seeks straight to `2026-11-05 15:15:00` and walks 50 rows backward.

⌨️ **TYPE** *(insert in Query 4 and remove `OFFSET 7500`)*:
```sql
  AND created_at <= '2026-11-05 15:15:00'
  AND (
      created_at < '2026-11-05 15:15:00'
      OR order_id < '607A1240-6432-4852-aA14-000029AAE6DB'
  )
```

🎤 **SAY ALOUD & DO:**
> Now let us verify every optimized query live using the top-right `Run` dropdown so our deliverable tab stays 100 percent clean. First, I am clicking inside **Query 1** in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Explain Analyze`.
> *(Pause 1.5 seconds.)*
> In the bottom pane, Query 1 now runs an `Index range scan` on `idx_orders_wh_status_created` reading only ___ rows in ___ milliseconds (cost ___ vs. `4,081` before)—well under our 25-millisecond SLA.
> Next, I am clicking inside **Query 2** in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Visual Explain Analyze` to prove the red Full Table Scan is eliminated without adding any index on `shipments`.
> *(Pause 1.5 seconds.)*
> Look at the bottom `Visual Explain Analyze` diagram: the red Full Table Scan is completely gone—replaced by a green index lookup on `idx_shipments_tracking` reading 1 row plus a primary-key lookup on `orders` in ___ milliseconds (cost ___ vs. `16,320` before).
> Next, I am clicking inside **Query 3** in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Explain Analyze` to verify double covering-index execution.
> *(Pause 1.5 seconds.)*
> The bottom `Explain Analyze` plan confirms `Covering index range scan` on `orders` using `idx_orders_wh_status_created` joined to `Covering index lookup` on `order_items` using `idx_items_order_sku_covering`—zero clustered table lookups on either table, slashing cost from `21,138` down to ___.
> Finally, I am clicking inside **Query 4** in the center editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Explain Analyze` to confirm reverse range-scan keyset pagination.
> *(Pause 1.5 seconds.)*
> The bottom `Explain Analyze` plan confirms `Index range scan (reverse)` on `idx_orders_wh_status_created` reading only 50 rows with zero filesort in ___ milliseconds! Now, leaving my cursor inside Query 4, I am opening the top-right `Run` dropdown and clicking `Run Current Statement` to prove exact page-301 row parity against our baseline run.
> *(Pause 1.5 seconds.)*
> Look at row 1 in the bottom Result grid: `order_id` `91ADEEC9-C58B-4E86-aBA1-000244F49393` at `2026-11-05 15:07:00`, with 50 rows returned—100 percent identical to baseline page 301.

---

### Stage 5: Save Migration, Visual Schema Confirm & Capture Live Audit Script (22:00 – 28:00)

#### 5.1 Save `V001__fulfillment_innodb_optimization.sql` (`final output 1.sql`)
🎤 **SAY ALOUD & DO:**
> Reviewing our clean deliverable tab from line 1 to the bottom confirms `USE fulfillment_db`, both `ALGORITHM=INPLACE, LOCK=NONE` `ALTER TABLE` statements, `ANALYZE TABLE`, and all four rewritten production queries are intact with zero scratch code. I am clicking `File` in the top macOS menu bar and clicking `Save As...` to save our primary migration deliverable.
> *(Pause 1.5 seconds.)*
> In the macOS Save dialog, I am clicking `Downloads` in the left sidebar, double-clicking `mysql_t5`, typing `V001__fulfillment_innodb_optimization.sql` in the `Save As` field, and clicking `Save` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> The top editor tab header now displays `V001__fulfillment_innodb_optimization.sql`, confirming the complete file is saved on disk.

#### 5.2 Visually Confirm Updated Indexes in Left `SCHEMAS` Sidebar
🎤 **SAY ALOUD & DO:**
> Now I want to visually confirm MySQL's live data dictionary matches our online DDL changes. I am right-clicking `fulfillment_db` in the left `SCHEMAS` sidebar and clicking `Refresh` to reload table metadata.
> *(Pause 1.5 seconds.)*
> In the left `SCHEMAS` sidebar, I am clicking the disclosure triangles next to `Tables`, `orders`, and `Indexes` to verify `idx_orders_wh_status_created` is active while `idx_orders_customer` and `idx_orders_status_warehouse` are gone.
> *(Pause 1.5 seconds.)*
> Next, in the left `SCHEMAS` sidebar, I am clicking the disclosure triangles next to `order_items` and `Indexes` to verify `idx_items_order_sku_covering` is active while both `idx_items_order_id` and `idx_items_order_sku` have been removed.

#### 5.3 Re-Run InnoDB Audits as Text & Save Verification Script (`final output 2.sql`)
🎤 **SAY ALOUD & DO:**
> Finally, I am clicking the `Untitled.sql` header in the top editor tab bar so we can re-run our exact baseline audits apples-to-apples and embed the live post-optimization storage numbers inside our reusable verification script. First, I am placing my cursor on line 11 (`sys.schema_redundant_indexes`) in the center `Untitled.sql` editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Run Current Statement` to verify zero shadowed indexes remain.
> *(Pause 1.5 seconds.)*
> The bottom Result grid returns `0` rows—proving zero redundant indexes remain in `fulfillment_db`.
> Next, I am placing my cursor on line 1 (`information_schema.TABLES`) in the center `Untitled.sql` editor, clicking the dropdown arrow on the blue `Run` button in the top-right toolbar, and clicking `Run (Results as Text)` so MySQL Workbench renders our post-optimization storage ratios as a copyable ASCII table.
> *(Pause 1.5 seconds.)*
> Look at the bottom `Output` pane: `orders` secondary index space dropped from `41.22` down to ___ megabytes, `order_items` secondary index space plunged from `47.27` down to ___ megabytes (over a 60 percent reduction), and `shipments` stays clean at ___ megabytes.
> I am clicking the Copy icon in the top-right corner of the bottom `Output` result box to copy the formatted ASCII table to the clipboard.
> *(Pause 1.5 seconds.)*
> Clicking after line 20 in the center `Untitled.sql` editor, I am pressing Enter twice, typing an opening block comment `/* Post-Optimization InnoDB Storage Audit`, pressing Enter, pressing Command+V to paste our live audit table, pressing Enter, and typing `*/` so the file stays 100 percent valid runnable SQL while preserving the exact live output numbers for peer review.
> *(Paste the copied ASCII table inside the `/* ... */` block.)*
> Now I am clicking `File` in the top macOS menu bar and clicking `Save As...` to save our second deliverable.
> *(Pause 1.5 seconds.)*
> In the macOS Save dialog, I am selecting `Downloads` → `mysql_t5`, typing `V002__innodb_audit_and_verification_queries.sql` in the `Save As` field, and clicking `Save` in the bottom-right corner.
> *(Pause 1.5 seconds.)*
> The top editor tab header now displays `V002__innodb_audit_and_verification_queries.sql`. Both verified deliverables—`V001__fulfillment_innodb_optimization.sql` and `V002__innodb_audit_and_verification_queries.sql`—are saved cleanly in `mysql_t5`, every query beats our 25-millisecond p99 SLA with verified parity, and zero redundant indexes remain. I am ready to stop the recording.

---

## Part 5: Packaging Blueprint & Studio Submission Cards

### A. `Deliverables.zip` Exact Flat Structure
```text
Deliverables/
├── input 1.sql            # exact 001_fulfillment_schema_and_seed.sql
├── input 2.sql            # exact fulfillment_slow_queries.sql
├── final output 1.sql     # exact untouched ~/Downloads/mysql_t5/V001__fulfillment_innodb_optimization.sql
└── final output 2.sql     # exact untouched ~/Downloads/mysql_t5/V002__innodb_audit_and_verification_queries.sql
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
> Input files (`input 1.sql` and `input 2.sql`) were AI-generated before recording using Gemini and pre-loaded into a local Docker MySQL 8.4 LTS instance (`fulfillment_db`). All diagnostics, `Explain Analyze` / `Visual Explain Analyze` profiling, `ALGORITHM=INPLACE, LOCK=NONE` online DDL migrations, and deliverable exports (`final output 1.sql` and `final output 2.sql`) were performed live inside MySQL Workbench 26.10.0 with zero AI assistants.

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
