# Project Dawn — SWE Task 4 Master Guide (New 3-Task Chain): Brownfield Observability Triage, PromQL Histogram & Error-Budget Remediation, Root-Cause Saturation Analysis & Unified Alerting (`Grafana`)

> [!IMPORTANT]
> **Domain (locked in Studio):** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
> **Main app:** `Grafana` (solo app — 100% of screen time in Chrome at `http://localhost:3000`, Grafana OSS 11.4.0 with ZERO AI assistants!).
> **Chain position:** **`Starts a new chain`** (Task 4 → Task 5 → Task 6 Grafana SRE Observability chain!).
> **Target recording length:** `20–25 min` (hard floor `15:00`, ceiling `50:59`; intro ≤ `2:00`, epilogue ≤ `4:00`).
> **Typing limit:** `35%` (Coding/SWE task) — **ultra-low `~9–12%` typing** (~450 hand-typed PromQL chars total; >85% visual Grafana GUI workflow!).
> **Task Variety (MANDATORY!):** Change at least ONE macOS desktop setting from your previous task (e.g., switch **Appearance Dark ↔ Light**, change Desktop wallpaper, change Accent Color, or move **Dock Left ↔ Right**) and record it in Studio's Display card!

All files for Task 4 live in this folder:

```text
dawn-swe-grafana/
├── grafana_sre_triage_and_slo_guide.md                 <-- this guide
├── docker-compose.yml                                  <-- boots metrics-exporter + Prometheus + Grafana OSS 11.4
├── exporter/
│   └── exporter.py                                     <-- deterministic 4-service Prometheus telemetry simulator
├── prometheus/
│   └── prometheus.yml                                  <-- 5s scrape config for checkout-platform
├── grafana/provisioning/datasources/
│   └── prometheus.yml                                  <-- auto-provisions Checkout Prometheus datasource
└── inputs/
    ├── checkout_platform_overview_legacy.json          <-- legacy dashboard ("input 1.json" — zero bug hints!)
    └── slo_and_incident_spec.md                        <-- operational SLO & alerting spec ("input 2.md")
```

---

## Part 0: Why This Passes Project Dawn Complexity (Senior SRE Depth)

| Aspect | Legacy Dashboard (`input 1.json` — Misleading!) | Remediated Production SRE Setup (This Task) |
|---|---|---|
| **Latency visibility** | `avg by (service) (rate(..._sum)/rate(..._count))` shows `payment-gateway` at **`~120 ms`** (green under `400 ms`!) — completely hiding bimodal tail timeouts | **`histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket{service=~"$service"}[5m])))`** exposes **`payment-gateway` p99 at `~1.3 s`** (3.3× over SLO!) and **`checkout-api` p99 at `~0.9 s`** |
| **Error-rate accuracy** | `sum by (service) (irate(http_requests_total{status=~"4..|5.."}[5m])) / ...` uses spiky 2-point `irate()` and mixes `4xx` client validation errors with `5xx` server errors, causing noisy false alarms on `auth-svc` (`4–12%`) | **`sum by (service) (rate(http_requests_total{service=~"$service",status=~"5.."}[5m])) / sum by (service) (rate(http_requests_total{service=~"$service"}[5m]))`** isolates true server availability, proving `auth-svc` is healthy (`~0.06%`) while `payment-gateway` (`~1.8%` = `3.6×` burn!) and `checkout-api` (`~1.1%` = `2.2×` burn!) breach the `0.5%` error budget |
| **Root-cause diagnosis** | Blind aggregate `sum(rate(http_requests_total[5m]))` hides per-service traffic and lacks infrastructure saturation telemetry | Per-service throughput + dynamic `$service` variable + **`db_pool_connections_in_use / db_pool_connections_max`** panel pinpoints **`payment-gateway` DB pool pegged at `96–98%` saturation (`48–50 / 50`)** as the root cause driving tail latency and `5xx` cascades |
| **Actionable alerting** | Zero SLO-aligned alert rules; on-call paged by noisy transient `4xx` blips | Two Grafana Unified Alerting rules with **`For: 5m`** sustained pending periods (`p99 > 0.4 s` and `5xx > 1.0%` / `2×` burn rate) exported cleanly as GitOps provisioning YAML (`final output 2.yaml`) |

---

## Part 1: Studio Idea Submission (`Starts a new chain` — Paraphrase Everything!)

> [!WARNING]
> **Studio rule:** Write every field **in your own words** — never copy-paste verbatim from any AI.

### Card: `Describe idea`
- **`Domain*`:** `Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)`
- **`Goal*` (1–2 sentences)** *(reuse verbatim in neutral Goal Doc `Checkout Platform SRE Dashboard & Alerting Goal`, TaskRecorder Task Description, and `Metadata.rtf` → `Request:`)*:
  > *Investigate intermittent production checkout timeouts in Grafana by auditing an existing legacy observability dashboard (`checkout_platform_overview_legacy.json`) against live Prometheus telemetry and our SLO specification (`slo_and_incident_spec.md`), fixing misleading average-latency and `irate`/`4xx`-polluted error queries, diagnosing the underlying resource saturation bottleneck, and configuring sustained burn-rate alert rules. The result is a verified, remediated Grafana dashboard JSON (`checkout_platform_slo_remediated.json`) and a GitOps-ready Grafana Unified Alerting YAML rule set (`checkout_platform_slo_alerts.yaml`).*

### Card: `Describe Apps`
- **`Main app*`:** `Grafana`
- **`Supporting apps`:** *(leave blank — solo `Grafana`)*

### Card: `Select Chain`
- **`Chain*`:** **`Starts a new chain`**

### Card: `Describe Expertise and workflow`

- **`Expertise 1 of 3: What*`** — paraphrase:
  > *(1) Importing and auditing a misleading legacy Prometheus/Grafana dashboard against live multi-service telemetry (`checkout-api`, `payment-gateway`, `inventory-svc`, `auth-svc`) in Grafana Explore and Panel Editor; (2) diagnosing bimodal tail-latency masking caused by averaging `_sum/_count` and replacing it with mathematically valid multi-instance `histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket[5m])))`; (3) replacing noisy two-sample `irate()` and `4xx|5xx` error-rate queries with smooth `rate(...[5m])` server-side `status=~"5.."` availability calculations aligned to a 99.5% SLO (0.5% error budget), eliminating false `auth-svc` pages while exposing `payment-gateway` (`~1.8%`, 3.6× burn) and `checkout-api` (`~1.1%`, 2.2× burn); (4) adding per-service traffic, a multi-value `$service` template variable, and a DB connection-pool saturation ratio panel (`db_pool_connections_in_use / db_pool_connections_max`) pinpointing `payment-gateway` at 96–98% pool exhaustion as the causal root cause; (5) authoring sustained (`For: 5m`) Unified Alerting rules for p99 latency (`> 0.4 s`) and 2× error-budget burn (`> 1.0%` 5xx) and exporting both dashboard JSON and alert provisioning YAML.*

- **`Expertise 2 of 3: Why*`** — paraphrase:
  > *Production Prometheus/Grafana observability contains subtle statistical and operational traps that only experienced SRE and backend engineers catch: averaging `_sum/_count` hides severe bimodal tail latencies (`p99` 3× over SLO while average looks green); averaging pre-computed quantiles across pods (`avg(histogram_quantile(...))`) is mathematically invalid—raw cumulative `_bucket` series must be summed `by (le, service)` first; `irate()` amplifies transient scrape spikes into alert storms; mixing `4xx` client validation errors with `5xx` server failures destroys SLO signal-to-noise; and correlating Golden Signals with saturation metrics separates symptoms (`checkout-api` timeouts) from root cause (`payment-gateway` DB pool exhaustion).*

- **`Expertise 3 of 3: Novice*`** *(how a novice fails AND why you wouldn't)* — paraphrase:
  > *A novice trusts the green ~120 ms average latency panel (missing the 1.3 s p99 breach) or tries to fix it with mathematically broken `avg(histogram_quantile(0.99, rate(...)))`, keeps `irate()` and `4xx|5xx` in the error-rate panel (blaming healthy `auth-svc` for client 400s), leaves throughput collapsed into one blind `sum()` line, forgets to investigate saturation telemetry, and configures instant `0m` threshold alerts that page on transient blips. I avoid every trap by auditing live metrics in Grafana Explore, aggregating histogram buckets `sum by (le, service)` before `histogram_quantile(0.99, ...)`, isolating server `5xx` with `rate(...[5m])`, correlating DB pool saturation to isolate `payment-gateway` (96–98%) as root cause, and enforcing `For: 5m` sustained SLO alert rules exported cleanly for GitOps.*

- **`Anticipated judgment calls*`** *(4 numbered calls with trade-offs, experience rationale, and dependencies)* — paraphrase:
  > *1. `histogram_quantile(0.99, sum by (le, service) (rate(..._bucket[5m])))` vs. average latency or averaging per-pod quantiles: Depends on inspecting live histogram buckets in Grafana Explore and seeing bimodal latency on `payment-gateway`. Weigh keeping `_sum/_count` average (smooth, cheap, but hides 5% tail timeouts at 1.3 s behind a 120 ms mean) or writing `avg(histogram_quantile(...))` (mathematically invalid across instances) vs. summing raw cumulative buckets `by (le, service)` before computing the 99th percentile. Summing buckets first accurately exposes the 1.3 s `payment-gateway` and 0.9 s `checkout-api` SLO breaches.*
  > *2. `rate(...[5m])` on `status=~"5.."` vs. legacy `irate(...[5m])` on `status=~"4..|5.."`: Depends on inspecting per-status error breakdowns across all 4 services (`auth-svc` has ~4% client `400`s with periodic retry spikes but `< 0.1%` `5xx`, whereas `payment-gateway` has `~1.8%` `503`s). Weigh keeping `4xx` included and using `irate()` (hyper-reactive, pages on client input errors) vs. `rate(...[5m])` filtered strictly to `5xx` server errors. Isolating `5xx` over 5-minute rolling rates eliminates false `auth-svc` pages and accurately quantifies `3.6×` and `2.2×` error-budget burn on `payment-gateway` and `checkout-api`.*
  > *3. Correlating Golden Signals with DB connection-pool saturation (`db_pool_connections_in_use / db_pool_connections_max`) + `$service` variable vs. stopping at HTTP metrics: Depends on noticing both `payment-gateway` and `checkout-api` breach p99 and 5xx simultaneously. Weigh stopping after fixing HTTP latency/error panels (shows symptom only) vs. exploring infrastructure gauges in Prometheus and adding a DB pool saturation panel plus a multi-value `$service` template variable. Adding pool saturation proves `payment-gateway` is pegged at 96–98% (`48–50/50`) while `checkout-api` sits at ~36%, distinguishing the upstream root cause from the downstream casualty.*
  > *4. Sustained `For: 5m` SLO burn-rate Unified Alerting rules (`p99 > 0.4 s` and `5xx > 1.0%` = `2×` burn) with `NoDataState: KeepLast` vs. instant static `0m` alerts: Depends on the 99.5% availability SLO (0.5% error budget) and anti-noise requirements in `slo_and_incident_spec.md`. Weigh instant `For: 0m` alerting on raw 0.5% error rate (pages immediately on transient scrape hiccups) vs. requiring 5 minutes sustained breach above `0.4 s` p99 and `> 1.0%` (`2×` burn) exported as provisioning YAML. The 5-minute pending period and `2×` burn threshold prevent pager fatigue while guaranteeing timely escalation.*

- **`Workflow 1 of 4: Phases*`** — paraphrase:
  > *(1) Open Grafana (`localhost:3000`) with side-by-side Goal Doc visible at `00:00`, verify `Checkout Prometheus` datasource, and import `checkout_platform_overview_legacy.json` (`input 1.json`) via Dashboards → Import; (2) diagnose the legacy panels (green ~120 ms avg hiding tail timeouts, spiky `auth-svc` `4xx|5xx` false alarms, blind total RPS) and inspect raw metrics in Grafana Explore to discover bimodal histogram buckets and `payment-gateway` DB pool saturation; (3) add a dynamic multi-value `$service` template variable and remediate all 3 legacy panels (valid `histogram_quantile(0.99, sum by (le, service) (rate(..._bucket[5m])))`, `rate(...[5m])` `5xx`-only error rate with 0.5%/1.0% thresholds, per-service throughput) plus add Panel 4 (`DB Connection Pool Saturation`) pinpointing `payment-gateway` at 96–98%; (4) save the dashboard, test `$service` filtering on `payment-gateway`, and export `checkout_platform_slo_remediated.json` (`final output 1.json`) from Grafana UI; (5) create two sustained (`For: 5m`) Grafana Unified Alerting rules (`CheckoutP99LatencyBreach` > 0.4 s and `Checkout5xxBurnRateHigh` > 1.0%) in folder `Checkout SRE`, preview live firing evaluation, and export `checkout_platform_slo_alerts.yaml` (`final output 2.yaml`).*

- **`Workflow 2 of 4: Rising complexity*`** — paraphrase:
  > *Progresses from importing and critiquing a misleading legacy dashboard, to exploring raw Prometheus histogram buckets, status counters, and saturation gauges in Grafana Explore, to authoring statistically valid PromQL `histogram_quantile` and 5xx SLO burn-rate panels with dynamic template variables, to isolating root-cause DB pool exhaustion (`96–98%` on `payment-gateway`) from downstream symptoms (`checkout-api`), and finally building and exporting GitOps-ready Unified Alerting rules.*

- **`Workflow 3 of 4: Constraints and decisions*`** — paraphrase:
  > *Constraints: `p99` latency `< 400 ms (0.4 s)` per service over 5m; server-side availability `>= 99.5%` (`0.5%` 30d error budget) excluding client `4xx` errors; sustained `For: 5m` alert pending period firing at `p99 > 0.4 s` or `> 2×` burn (`> 1.0%` 5xx); per-service visibility with dynamic `$service` filter and root-cause saturation panel; export clean dashboard JSON and alert provisioning YAML. Decisions: `sum by (le, service)` before `histogram_quantile(0.99, ...)`; `rate(...[5m])` `status=~"5.."` over `irate` `4..|5..`; DB connection-pool saturation panel isolating `payment-gateway`; `For: 5m` Unified Alerting rules with `KeepLast` NoData handling.*

- **`Workflow 4 of 4: Changes to your files*`** — paraphrase:
  > *The misleading legacy 3-panel dashboard (`input 1.json`) is transformed into a 4-panel SLO-compliant Golden Signals & Root-Cause dashboard with a `$service` template variable (`final output 1.json`), and the written SLO alerting requirements (`input 2.md`) are operationalized into two live Grafana Unified Alerting rules exported as GitOps provisioning YAML (`final output 2.yaml`).*

- **`Your input files*`** (`+ Add Item`):
  - Item `1` · `.json` · `checkout_platform_overview_legacy.json` — Synthetic, PII-free legacy Grafana dashboard JSON created with Gemini before recording containing 3 existing platform overview panels (`API Latency Overview`, `Platform Error Rate`, `Total Request Throughput`) with zero bug-hint comments.
  - Item `2` · `.md` · `slo_and_incident_spec.md` — Synthetic operational specification created with Gemini before recording listing the 4 services, reported checkout timeout symptoms, latency/availability SLO targets, burn-rate alert thresholds, and required deliverables.
- **`Your final output files*`** (`+ Add Item`):
  - Item `1` · `.json` · `checkout_platform_slo_remediated.json` — Verified 4-panel remediated Grafana dashboard JSON exported directly from Grafana UI (`p99` histogram latency, `5xx`-only rolling error rate, per-service throughput, DB pool saturation, and `$service` variable).
  - Item `2` · `.yaml` · `checkout_platform_slo_alerts.yaml` — Provisioning-ready Grafana Unified Alerting YAML exported from Grafana Alerting containing both sustained `For: 5m` SLO alert rules (`p99 > 0.4 s` and `5xx > 1.0%`).

---

## Part 2: Gemini Prompt (For `input 1.json` & `input 2.md` Head-Start Disclosure)

Before recording, run this in **Gemini** for compliant head-start disclosure (`AI-generated before recording`):

```text
Create two synthetic, PII-free input files for a local Grafana + Prometheus microservices
observability scenario (`checkout-api`, `payment-gateway`, `inventory-svc`, `auth-svc`,
datasource UID `checkout-prom`):
1) `checkout_platform_overview_legacy.json` — a realistic legacy Grafana dashboard JSON with
   3 timeseries panels (`API Latency Overview` using `avg by (service) (rate(http_request_duration_seconds_sum[5m]) / rate(http_request_duration_seconds_count[5m]))`,
   `Platform Error Rate` using `sum by (service) (irate(http_requests_total{status=~"4..|5.."}[5m])) / sum by (service) (irate(http_requests_total[5m]))`,
   and `Total Request Throughput` using `sum(rate(http_requests_total[5m]))`). Use ONLY neutral
   panel titles — DO NOT put any bug hints or problem comments anywhere in the JSON!
2) `slo_and_incident_spec.md` — a concise operational spec stating the 4 services, intermittent
   checkout timeout symptoms, p99 < 400 ms latency SLO, 99.5% server availability SLO (0.5%
   30-day error budget, excluding client errors), For: 5m sustained alerting at >400 ms p99 or
   >2x burn (>1.0% 5xx), root-cause visibility requirements, and required JSON/YAML deliverables
   (NO hints about which PromQL queries are broken!).
```

---

## Part 3: Pre-Recording Setup & Desktop Variety Checklist

- [ ] **MANDATORY Task Variety (different from Task 3!):** Change at least ONE macOS desktop setting from your previous task (e.g., switch **Appearance Dark ↔ Light**, change Desktop wallpaper, change Accent Color, or move **Dock Left ↔ Right**) and record it in Studio's **Display** card!
- [ ] **Menu-bar clock shows seconds**, default cursor, **no full screen** (ordinary window Fill).
- [ ] **Docker Stack Running & Warmed (> 2 minutes before recording so 5m graphs have smooth curves!):**
  ```bash
  cd /path/to/mercor-tasks/dawn-swe-grafana
  /Applications/Docker.app/Contents/Resources/bin/docker compose down -v && /Applications/Docker.app/Contents/Resources/bin/docker compose up -d
  ```
  Wait ~2 minutes so Prometheus has populated live time-series curves on `localhost:3000`.
- [ ] **Clean Grafana Starting State (`http://localhost:3000`):** Log in as `ops_admin` / `ops_password` BEFORE recording, confirm `Checkout Prometheus` datasource is connected, confirm **zero** imported dashboards and **zero** alert rules exist yet, leave Chrome Tab 2 open on Grafana's clean Home page (`http://localhost:3000`), and minimize or place behind the Goal Doc.
- [ ] **Clean neutral folder `~/Downloads/grafana_t4/`:** Contains **ONLY** the 2 input files:
  1. `checkout_platform_overview_legacy.json`
  2. `slo_and_incident_spec.md`
- [ ] **Goal Doc Open Side-by-Side From Frame `00:00` (CRITICAL!):** Open Chrome Google Doc titled **`Checkout Platform SRE Dashboard & Alerting Goal`** showing ONLY your approved `Goal*` text, and arrange **Chrome Goal Doc and TaskRecorder side-by-side** so the Goal Doc is already visible at **`00:00`**!
- [ ] **TaskRecorder 2.5.0:** Exact approved `Goal*` in Task Description, `Used Apps` = **`Grafana`**, all 3 permissions green, mic checked.
- [ ] **Accessibility Inspector:** Running (red-button closed, dot under Dock icon). **Slack & unused apps QUIT.** Focus → Do Not Disturb ON.

---

## Part 4: Self-Sufficient Real-Time Recording Script (`20–24 Minutes`, `~10%` Typing!)

> [!IMPORTANT]
> **All Reviewer Rules Built In (Zero Repeat Mistakes):**
> - **Goal Doc visible at `00:00`:** Chrome Goal Doc and TaskRecorder sit **side-by-side** before clicking Start Recording.
> - **100% Self-Sufficient Speech (`🎤 SAY ALOUD & DO`):** Every single click, menu item, tab switch, panel button, PromQL explanation, threshold entry, export click, and verification is spoken directly inside the quotes — ZERO hidden action lists!
> - **Explicit `"Where"` on Every Click:** Always name the UI element + screen region (`in the left Grafana navigation menu`, `in the top-right dashboard toolbar`, `in the bottom Query Editor pane`, `in the right Panel Options sidebar`).
> - **Click Pacing (`< 10%` fast clicks):** Pause **`~1.5 s`** after EVERY mouse click!

---

### SECTION A — Side-by-Side Goal Doc (`00:00`) & Open Clean Grafana (`00:00 – 01:30`)

*(BEFORE hitting Record: Chrome Goal Doc `Checkout Platform SRE Dashboard & Alerting Goal` is ALREADY open on the left/center and TaskRecorder sits right beside it **side-by-side**! Click **Start Recording** in TaskRecorder, pause 1.5 s, click TaskRecorder's yellow `-` button.)*

**🎤 SAY ALOUD & DO:**
> "Shown in the Chrome window on the left side of the screen from the start is our observability goal: customers report intermittent checkout timeouts, yet our legacy Grafana dashboard (`checkout_platform_overview_legacy.json`) displays low average latency while firing noisy `auth-svc` error alerts. Following our SLO specification (`slo_and_incident_spec.md`), I will audit the legacy dashboard in Grafana against live Prometheus metrics, replace invalid average-latency and `irate`/`4xx`-polluted error queries with proper `p99` histogram quantiles and `5xx`-only burn-rate calculations, uncover the underlying resource saturation root cause, configure sustained 5-minute SLO alert rules, and export both `checkout_platform_slo_remediated.json` and `checkout_platform_slo_alerts.yaml`.
>
> Now I will click the Grafana tab in the top Chrome tab bar, pause a second, and maximize the browser window using Window Fill so Grafana occupies the full workspace cleanly."

---

### SECTION B — Import Legacy Dashboard (`input 1.json`) & Diagnose All 3 Flaws (`01:30 – 05:30`)

#### Step B1 — Import `checkout_platform_overview_legacy.json` via Grafana UI

**🎤 SAY ALOUD & DO (pause `~1.5 s` after EVERY click!):**
> "Starting from Grafana's clean Home page logged in as `ops_admin`, I will click `Dashboards` in the left Grafana navigation menu and pause a second—confirming no dashboards are imported yet. In the top-right toolbar of the Dashboards page, I will click the blue `New` button, pause a second, and click `Import` in the dropdown menu.
>
> On the Import dashboard page in the center pane, I will click `Upload dashboard JSON file`, navigate into `Downloads` → `grafana_t4`, select `checkout_platform_overview_legacy.json`, and click `Open`. Confirming the dashboard name `Checkout Platform Overview` and folder `Dashboards`, I will click the blue `Import` button at the bottom-left."

#### Step B2 — Inspect Legacy Panels & Diagnose Why Customers See Timeouts Despite "Green" Charts

**🎤 SAY ALOUD & DO (hover slowly over each of the 3 panels while explaining!):**
> "Now `Checkout Platform Overview` is live in the center dashboard canvas. Examining all three panels against our SLO specification (`p99 < 400 milliseconds` and `99.5%` server availability), three severe blind spots jump out immediately:
> First, look at `API Latency Overview` at the top-left: every service sits below `150 milliseconds`—`payment-gateway` reads roughly `___` milliseconds—looking completely green under our `400-millisecond` threshold. Clicking the three-dot menu at the top-right of `API Latency Overview` and clicking `Edit`, look at the PromQL expression in the bottom Query Editor pane: `avg by (service) (rate(http_request_duration_seconds_sum[5m]) / rate(http_request_duration_seconds_count[5m]))`. Computing the arithmetic mean hides bimodal tail timeouts whenever 95 percent of requests are fast and 5 percent stall for over a second! Clicking `Back to dashboard` at the top-left toolbar.
>
> Second, look at `Platform Error Rate` at the top-right: `auth-svc` shows huge noisy spikes jumping between `___` percent and `___` percent, drowning out `payment-gateway` and `checkout-api`. Clicking the three-dot menu at the top-right of `Platform Error Rate` and clicking `Edit`, the bottom Query Editor shows `sum by (service) (irate(http_requests_total{status=~"4..|5.."}[5m])) / sum by (service) (irate(http_requests_total[5m]))`. Two major flaws: `irate()` computes an instant rate from only the last two scrape points, turning brief client retry bursts into violent alert spikes, and `status=~"4..|5.."` lumps client `4xx` validation errors together with `5xx` server failures. Clicking `Back to dashboard` at the top-left toolbar.
>
> Third, `Total Request Throughput` across the bottom collapses all four microservices into a single `total_rps` line using `sum(rate(http_requests_total[5m]))` without `by (service)`, giving zero per-service visibility and zero infrastructure saturation context."

---

### SECTION C — Explore Raw Telemetry, Add `$service` Variable & Fix Latency Panel (`05:30 – 10:30`)

#### Step C1 — Verify Root-Cause Saturation Metrics in Grafana Explore

**🎤 SAY ALOUD & DO:**
> "Before editing the dashboard, I will click `Explore` in the left Grafana navigation menu and pause a second so we can inspect what infrastructure metrics Prometheus scrapes from `checkout-platform`. In the top Query Editor of Explore, I will click the `Metric` dropdown (or click `Metrics browser` / switch to `Code` mode on the right of the query bar) to list available metrics. Notice we have `http_request_duration_seconds_bucket` (cumulative latency histograms), `http_requests_total` (labeled by `status`), plus `db_pool_connections_in_use` and `db_pool_connections_max` database connection-pool gauges!
>
> Clicking `Code` at the right of the Query Editor in Explore, I will type `sum by (service) (db_pool_connections_in_use) / sum by (service) (db_pool_connections_max)`—dividing active checked-out connections by configured pool capacity per service—and click the blue `Run query` button at the top-right toolbar."

**⌨️ TYPE in Explore Query Editor (1 short line):**
```promql
sum by (service) (db_pool_connections_in_use) / sum by (service) (db_pool_connections_max)
```

**🎤 SAY ALOUD & DO:**
> "Look at the graph in the center pane of Explore: `payment-gateway` is pegged at **`___` percent** (`0.96`–`0.98`, almost 100 percent database connection-pool exhaustion!), while `checkout-api` sits near `___` percent and `auth-svc` and `inventory-svc` sit below `25` percent. We have a strong root-cause hypothesis: `payment-gateway` DB pool exhaustion is queuing requests into tail timeouts and `503` errors cascading into `checkout-api`!
>
> Clicking `Dashboards` in the left Grafana navigation menu, pause a second, and click `Checkout Platform Overview` to begin remediating our dashboard."

#### Step C2 — Add Dynamic Multi-Value `$service` Template Variable

**🎤 SAY ALOUD & DO:**
> "In the top-right dashboard toolbar, I will click `Edit`, pause a second, then click `Settings` (gear icon) in the top-right toolbar, and click `Variables` in the left settings menu. Clicking the blue `Add variable` button in the center pane:
> - Under `Name`, I will type `service`.
> - Under `Label`, I will type `Service`.
> - Under `Data source`, `Checkout Prometheus` is already selected.
> - Under `Query type`, I will select `Label values`, set `Label` to `service`, and `Metric` to `http_requests_total`—so Grafana dynamically populates all four microservices (`auth-svc`, `checkout-api`, `inventory-svc`, `payment-gateway`) with zero hardcoded lists.
> - Scrolling down to `Selection options`, I will toggle ON both `Multi-value` and `Include All option` so on-call engineers can view all services together or isolate a single failing service.
> - Clicking `Apply` at the bottom-left, then clicking `Back to dashboard` at the top-left toolbar—confirming the `Service: All` dropdown now appears in the top-left dashboard header."

#### Step C3 — Remediate Panel 1: True `p99` Histogram Quantile Latency (`SLO < 400 ms`)

**🎤 SAY ALOUD & DO:**
> "Now I will click the three-dot menu at the top-right of `API Latency Overview` and click `Edit`. In the right Panel Options sidebar under `Title`, I will rename the panel to `Service p99 Latency (SLO < 400 ms)`.
>
> In the bottom Query Editor pane (switched to `Code` mode on the right), I will replace the misleading average query with `histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket{service=~"$service"}[5m])))`. Breaking down why every piece matters mathematically: `rate(..._bucket[5m])` calculates per-second bucket increments over a 5-minute rolling window handling counter resets automatically; `sum by (le, service)` aggregates raw cumulative buckets across both pods (`pod-a` and `pod-b`) while preserving the upper-bound `le` label—because averaging pre-computed quantiles across pods is mathematically invalid in Prometheus; and `histogram_quantile(0.99, ...)` interpolates the true 99th-percentile latency per service, scoped dynamically via `service=~"$service"`."

**⌨️ TYPE in Panel 1 Query Editor:**
```promql
histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket{service=~"$service"}[5m])))
```

**🎤 SAY ALOUD & DO:**
> "Clicking `Run queries` (or clicking outside the query box) and pausing a second—look at the graph in the center preview pane! The hidden incident immediately explodes into view: `payment-gateway` p99 is **`___` seconds** (over 3× our `400-millisecond` SLO!) and `checkout-api` p99 is **`___` seconds** (over 2× our SLO!), while `auth-svc` and `inventory-svc` stay healthy below `150 milliseconds`.
>
> In the right Panel Options sidebar under `Thresholds`, confirming `0.4` (`400 ms`) is set to red and setting `Show thresholds` to `As lines` so the `400 ms` SLO line is visually clear on the chart. Clicking `Back to dashboard` at the top-left toolbar."

---

### SECTION D — Fix Error Rate, Split Throughput & Add Root-Cause Saturation Panel (`10:30 – 15:00`)

#### Step D1 — Remediate Panel 2: Smooth `5xx`-Only Server Error Rate (`SLO < 0.5%`, Burn Alert `> 1.0%`)

**🎤 SAY ALOUD & DO:**
> "Clicking the three-dot menu at the top-right of `Platform Error Rate` and clicking `Edit`: in the right Panel Options sidebar under `Title`, I will rename the panel to `Server 5xx Error Rate (SLO < 0.5%)`.
>
> In the bottom Query Editor pane, I will replace `irate` and `status=~"4..|5.."` with `sum by (service) (rate(http_requests_total{service=~"$service",status=~"5.."}[5m])) / sum by (service) (rate(http_requests_total{service=~"$service"}[5m]))`. Switching from `irate()` to `rate(...[5m])` averages counter growth smoothly across all scrapes in the 5-minute window instead of reacting violently to two adjacent points, and restricting the numerator strictly to `status=~"5.."` separates server availability failures from client `4xx` validation errors."

**⌨️ TYPE in Panel 2 Query Editor:**
```promql
sum by (service) (rate(http_requests_total{service=~"$service",status=~"5.."}[5m])) / sum by (service) (rate(http_requests_total{service=~"$service"}[5m]))
```

**🎤 SAY ALOUD & DO:**
> "Clicking `Run queries` and pausing a second—look at the dramatic turnaround in the center preview pane! The noisy `auth-svc` false alarms vanish completely—`auth-svc` drops to **`___` percent** (completely healthy!), while `payment-gateway` (`___` percent, over `3.5×` our `0.5%` error budget!) and `checkout-api` (`___` percent, over `2×` our error budget!) stand out unmistakably as the real server failures.
>
> In the right Panel Options sidebar under `Thresholds`, I will keep `0.005` (`0.5%` SLO) as yellow/orange, add a red threshold at `0.01` (`1.0%` = `2×` burn rate), and set `Show thresholds` to `As lines`. Clicking `Back to dashboard` at the top-left toolbar."

#### Step D2 — Remediate Panel 3 (`Per-Service Throughput`) & Add Panel 4 (`DB Connection Pool Saturation`)

**🎤 SAY ALOUD & DO:**
> "Clicking the three-dot menu at the top-right of `Total Request Throughput` and clicking `Edit`: in the right Panel Options sidebar under `Title`, I will rename it to `Request Throughput by Service`, and in the bottom Query Editor pane change `sum(rate(http_requests_total[5m]))` to `sum by (service) (rate(http_requests_total{service=~"$service"}[5m]))` and set `Legend` to `{{service}}` so every microservice's RPS is visible individually. Clicking `Back to dashboard` at the top-left toolbar, then dragging the bottom-right resize handle of `Request Throughput by Service` from full width (`24`) to half width (`12`) so our new saturation panel sits right beside it.
>
> Now in the top-right dashboard toolbar, I will click `Add` → `Visualization` to create Panel 4. In the right Panel Options sidebar:
> - Under `Title`, I will type `DB Connection Pool Saturation (Root Cause)`.
> - Under `Standard options → Unit`, I will select `Percent (0.0-1.0)` (`percentunit`).
> - Under `Thresholds`, I will add an orange threshold at `0.8` (`80%`) and a red threshold at `0.9` (`90%`) with `Show thresholds` set to `As lines`.
>
> In the bottom Query Editor pane (switched to `Code` mode), I will type `sum by (service) (db_pool_connections_in_use{service=~"$service"}) / sum by (service) (db_pool_connections_max{service=~"$service"})` with `Legend` set to `{{service}}`—measuring active checked-out connections over configured pool capacity per service."

**⌨️ TYPE in Panel 4 Query Editor:**
```promql
sum by (service) (db_pool_connections_in_use{service=~"$service"}) / sum by (service) (db_pool_connections_max{service=~"$service"})
```

**🎤 SAY ALOUD & DO:**
> "Clicking `Run queries` and pausing a second—the center preview clearly shows `payment-gateway` pegged above the 90 percent red threshold at **`___` percent**, while `checkout-api`, `inventory-svc`, and `auth-svc` sit safely under 40 percent—pinpointing `payment-gateway` DB connection-pool exhaustion as the primary root cause behind both the 1.3-second tail latency and the `503` cascade into `checkout-api`. Clicking `Back to dashboard` at the top-left toolbar and positioning Panel 4 cleanly next to `Request Throughput by Service`."

---

### SECTION E — Save, Filter Test, Export JSON & Author Unified Alerting Rules (`15:00 – 20:30`)

#### Step E1 — Save Dashboard, Verify `$service` Filter & Export `final output 1.json`

**🎤 SAY ALOUD & DO:**
> "In the top-right dashboard toolbar, I will click the blue `Save dashboard` button, enter the save note `Remediated p99 histogram latency, 5xx SLO error rate, per-service RPS, $service variable, and DB pool saturation`, and click `Save`.
>
> Testing our dynamic template variable in the top-left dashboard header: I will click the `Service` dropdown, select `payment-gateway` alone, and pause a second—all four panels cleanly filter to `payment-gateway`, showing `___` s p99 latency, `___` percent 5xx rate, `___` req/s, and `___` percent DB pool saturation. Clicking the `Service` dropdown again, I will switch back to `All`.
>
> Now to export `final output 1.json`: in the top-right dashboard toolbar, I will click `Export` (or `Share` → `Export`), choose `Export as JSON`, toggle ON `Export the dashboard to use in another instance` (or keep clean JSON), click `Download file` / `Save to file`, and save inside `Downloads` → `grafana_t4` as `checkout_platform_slo_remediated.json`."

#### Step E2 — Create Two Sustained (`For: 5m`) SLO Alert Rules & Export `final output 2.yaml`

**🎤 SAY ALOUD & DO (pause `~1.5 s` after EVERY click!):**
> "Next, I will click `Alerting` → `Alert rules` in the left Grafana navigation menu and pause a second. In the top-right of the Alert rules page, I will click the blue `New alert rule` button to create Alert Rule 1 for our `p99 < 400 ms` latency SLO:
> - Under `1. Enter alert rule name`, I will type `CheckoutP99LatencyBreach`.
> - Under `2. Define query and alert condition`, select `Checkout Prometheus`, switch to `Code` mode, and enter `histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket[5m])))`.
> - Under the `Threshold` expression (`C`), set `IS ABOVE` **`0.4`** (`400 ms`), and click `Preview`—confirming `payment-gateway` and `checkout-api` immediately evaluate as **`Firing`** while `auth-svc` and `inventory-svc` stay **`Normal`**!
> - Under `3. Set evaluation behavior`: click `+ New folder` named `Checkout SRE`, click `+ New evaluation group` named `checkout-slo-alerts` with evaluation interval `1m`, and set `Pending period` (`For`) to **`5m`** so brief transient scrape spikes never page on-call.
> - Under `4. Configure labels and notifications` / `No data`, keep `Keep last state` (`KeepLast`) to prevent false alerts on brief exporter restarts, add label `severity = critical` and `slo = latency_p99`.
> - Click `Save rule and exit` at the top-right toolbar.
>
> Returning to Alert rules, I will click `New alert rule` again to create Alert Rule 2 for our `2×` server error-budget burn rate (`> 1.0%` 5xx):
> - Under `1. Enter alert rule name`, type `Checkout5xxBurnRateHigh`.
> - Under `2. Define query and alert condition` (`Checkout Prometheus`, `Code` mode), enter `sum by (service) (rate(http_requests_total{status=~"5.."}[5m])) / sum by (service) (rate(http_requests_total[5m]))`.
> - Under `Threshold` (`C`), set `IS ABOVE` **`0.01`** (`1.0%` = `2×` our `0.5%` 30-day error budget), and click `Preview`—confirming `payment-gateway` and `checkout-api` evaluate as **`Firing`** while `auth-svc` stays **`Normal`**!
> - Under `3. Set evaluation behavior`, select existing folder `Checkout SRE`, existing evaluation group `checkout-slo-alerts`, and set `Pending period` to **`5m`**.
> - Under labels, add `severity = critical` and `slo = availability_5xx`, and click `Save rule and exit` at the top-right toolbar.
>
> Now on the Alert rules page, expanding the `Checkout SRE` folder shows both `CheckoutP99LatencyBreach` and `Checkout5xxBurnRateHigh` active and evaluating cleanly. To export our GitOps provisioning YAML (`final output 2.yaml`), I will click `More` / the `Export` icon next to the `Checkout SRE` folder (or click `Export rules` at the top-right of the Alert rules page), select **`YAML`**, click **`Download`**, and save inside `Downloads` → `grafana_t4` as `checkout_platform_slo_alerts.yaml`."

---

### SECTION F — Crisp Verbal Epilogue (`20:30 – 21:45`, ≤ 4:00, ZERO typing!)

**🎤 SAY ALOUD & DO (click `Dashboards` in the left Grafana navigation menu → open `Checkout Platform Overview` so all 4 remediated panels are visible while speaking):**
> "Clicking `Dashboards` in the left Grafana navigation menu and opening `Checkout Platform Overview` to summarize our live findings: we audited the legacy dashboard against live Prometheus telemetry and resolved the root cause of the intermittent checkout timeouts.
>
> Our four key SRE decisions were: first, replacing misleading `_sum/_count` average latency with mathematically valid `histogram_quantile(0.99, sum by (le, service) (rate(http_request_duration_seconds_bucket[5m])))`, uncovering `payment-gateway` at `___` seconds and `checkout-api` at `___` seconds (well over our 400-millisecond SLO); second, replacing two-point `irate()` and `4xx|5xx` error queries with 5-minute rolling `rate()` strictly on `status=~"5.."`, eliminating noisy `auth-svc` client-error false alarms (`___` percent) while exposing `payment-gateway` (`___` percent, over 3.5× burn) and `checkout-api` (`___` percent, over 2× burn); third, adding per-service throughput, a dynamic `$service` variable, and DB connection-pool saturation (`db_pool_connections_in_use / db_pool_connections_max`), proving `payment-gateway` is pegged at `___` percent pool exhaustion as the causal bottleneck; and fourth, creating two sustained 5-minute pending (`For: 5m`) Unified Alerting rules (`CheckoutP99LatencyBreach` and `Checkout5xxBurnRateHigh`) exported cleanly as `checkout_platform_slo_alerts.yaml` alongside `checkout_platform_slo_remediated.json`.
>
> In a high-scale production cluster, we would pair these 5-minute burn alerts with multi-window fast/slow burn rules (`5m/1h` plus `30m/6h`) and Prometheus recording rules to keep dashboard queries fast over 30-day ranges. The classic mistake novices make is trusting average latency dashboards, averaging per-pod quantiles instead of summing raw histogram buckets first, or paging on-call on `4xx` client errors. Clicking `TaskRecorder` in the Dock and clicking Stop Recording. Thank you."

---

## Part 5: Packaging Blueprint (`Deliverables.zip`, `Metadata.rtf`, Studio Cards & Post-Upload Answers)

### 5.1 `Deliverables.zip` (Flat, No `__MACOSX`)
```text
Deliverables/
├── input 1.json          <-- checkout_platform_overview_legacy.json (unchanged starting input)
├── input 2.md            <-- slo_and_incident_spec.md (unchanged starting input)
├── final output 1.json   <-- checkout_platform_slo_remediated.json (exported from Grafana UI)
└── final output 2.yaml   <-- checkout_platform_slo_alerts.yaml (exported from Grafana Alerting UI)
```
Upload **4 items separately**: `video.mp4`, `recording_TIMESTAMP.zip` (raw unmodified), `Deliverables.zip`, and `Metadata.rtf` (outside the zip!).

### 5.2 `Metadata.rtf` Blueprint (Freshly Generated After Recording)
Ensure `Request:` matches `recording_TIMESTAMP/metadata.json` → `task_description` **character-for-character**:
```text
Domain: Software Engineering (Brownfield Repos, CI/CD, Cloud & Infra)
Main app: Grafana

Topology: Grafana (LOOKUP) -> Grafana (MODIFY) -> Grafana (CREATE) -> Grafana (LOOKUP) -> Grafana (CREATE)

Request: <exact TaskRecorder task_description / approved Goal*>

Task Description:
1. Start with the Goal document and TaskRecorder side-by-side, open Grafana, import checkout_platform_overview_legacy.json, and audit all three legacy panels against slo_and_incident_spec.md to diagnose average-latency tail masking, irate/4xx error noise, and missing per-service saturation visibility.
2. Explore live Prometheus metrics in Grafana Explore, inspecting db_pool_connections_in_use / db_pool_connections_max to identify payment-gateway DB connection-pool exhaustion (96-98%) as the upstream root cause.
3. Add a dynamic multi-value $service dashboard variable and remediate all three legacy panels with valid multi-instance histogram_quantile(0.99, sum by (le, service) (rate(..._bucket[5m]))), smooth rate(...[5m]) 5xx-only error rate with 0.5%/1.0% thresholds, per-service throughput, plus a new DB Connection Pool Saturation panel.
4. Save the dashboard, verify dynamic $service filtering on payment-gateway, and export checkout_platform_slo_remediated.json directly from Grafana UI.
5. Configure two sustained (For: 5m) Grafana Unified Alerting rules (CheckoutP99LatencyBreach > 0.4 s and Checkout5xxBurnRateHigh > 1.0% 5xx) in folder Checkout SRE, preview live firing status, and export checkout_platform_slo_alerts.yaml for GitOps provisioning.
```

### 5.3 Input & Artifact Files Card + Final Notes (Studio)
- Tick **`AI-generated file`**:
  - `input 1.json` (`checkout_platform_overview_legacy.json`) — Gemini, AI-generated before recording: synthetic legacy 3-panel Grafana dashboard JSON with neutral panel titles and zero bug hints.
  - `input 2.md` (`slo_and_incident_spec.md`) — Gemini, AI-generated before recording: synthetic checkout platform SLO & alerting specification.
- **Display card:** Log the exact macOS UI variety change relative to Task 3.
- **Final Notes:** Include `AI-generated before recording` for `input 1.json` and `input 2.md` (Gemini).
- **Click `Run full AutoQC` once** before submitting!

### 5.4 Post-Upload `Expertise and judgment*` Answer (Paraphrase in Your Own Words!)
> *Diagnosing hidden tail-latency breaches and noisy SLO alerting in Prometheus and Grafana requires multiple years of production SRE and observability experience because naive PromQL aggregations mathematically mask severe incidents while paging engineers on non-actionable client noise.*
>
> *1. **Aggregating cumulative histogram buckets (`sum by (le, service)`) before `histogram_quantile(0.99, ...)`:** Replacing the legacy `_sum/_count` mean revealed `payment-gateway` (`~1.3 s`) and `checkout-api` (`~0.9 s`) breaching our `400 ms` SLO by 2–3× even though their averages looked green (`~120 ms`). A less experienced engineer either trusts average latency or averages per-pod quantiles (`avg(histogram_quantile(...))`), which is statistically invalid across pods.*
> *2. **Switching from `irate()` + `4xx|5xx` to `rate(...[5m])` on `status=~"5.."`:** Isolating server-side `5xx` errors over a 5-minute rolling window proved `auth-svc` was healthy (`~0.06%` 5xx despite ~4% client `400`s) while exposing `payment-gateway` (`~1.8%`, `3.6×` burn) and `checkout-api` (`~1.1%`, `2.2×` burn). A novice leaves `irate()` and `4xx` in place, causing constant alert fatigue on client validation errors.*
> *3. **Adding DB connection-pool saturation (`db_pool_connections_in_use / db_pool_connections_max`) and a dynamic `$service` variable:** Rather than stopping at HTTP symptoms, correlating saturation metrics isolated `payment-gateway` pegged at `96–98%` pool utilization (`48–50/50`) vs. `checkout-api` at `~36%`, pinpointing the upstream bottleneck causing the downstream timeout cascade.*
> *4. **Configuring sustained `For: 5m` SLO burn-rate Unified Alerting rules (`> 0.4 s` p99 and `> 1.0%` 5xx) with `KeepLast` NoData handling:** Enforcing a 5-minute pending period and `2×` burn threshold prevents paging on transient scrape spikes while exporting clean GitOps provisioning YAML (`checkout_platform_slo_alerts.yaml`).*

---

## Part 6: 3-Task Grafana Chain Roadmap (Tasks 4 → 5 → 6)

| Task | Chain Position | Main App | Senior SRE Focus (Zero Repeats!) |
|---|---|---|---|
| **Task 4 (This Task)** | `Starts a new chain` | `Grafana` | Legacy dashboard audit, `histogram_quantile` p99 vs `avg`, `rate` `5xx` vs `irate` `4xx|5xx`, DB pool saturation root cause, sustained `For: 5m` Unified Alerting YAML |
| **Task 5** | `Continues a chain` (parent: Task 4) | `Grafana` | Multi-window fast/slow burn-rate SLO alerting (`5m/1h` + `30m/6h`), Notification Policies & Inhibition/Routing Trees (suppress downstream `checkout-api` alerts when upstream `payment-gateway` DB pool alert fires!), Maintenance Silences, and Contact-Point Templating |
| **Task 6** | `Continues a chain` (parent: Task 5) | `Grafana` | Cross-signal Observability in Grafana (Prometheus Metrics + **Loki** structured JSON Logs + LogQL `rate()`/`json` parsing + Data Links / Exemplars drilldown) to diagnose a hidden memory-leak & GC pause regression across pods |
