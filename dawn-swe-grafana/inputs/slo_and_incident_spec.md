# Checkout Platform — SLO & Incident Observability Specification

## Scope
Production microservices scraped into Prometheus (`Checkout Prometheus` datasource in Grafana):
- `checkout-api`
- `payment-gateway`
- `inventory-svc`
- `auth-svc`

## Reported Production Symptom
Customers are reporting intermittent checkout timeouts during peak traffic, yet the existing `Checkout Platform Overview` dashboard (`checkout_platform_overview_legacy.json`) shows API latency well below 200 ms across all services while paging on-call repeatedly for `auth-svc` error spikes.

## Operational SLO & Alerting Requirements
1. **Latency SLO:** 99th-percentile (`p99`) HTTP request latency must stay strictly below **400 ms (`0.4 s`)** per service over a 5-minute rolling window.
2. **Availability SLO:** Server-side availability must be at least **99.5%** (maximum **0.5%** server-side error budget over a 30-day window). Client-side validation errors must not trigger server availability pages.
3. **Burn-Rate Alerting:** Alert rules must evaluate over a sustained **5-minute pending period** (`For: 5m`) to avoid paging on brief scrape blips, firing when:
   - Service `p99` latency exceeds **400 ms (`0.4 s`)**, OR
   - Service server-side error-budget burn rate exceeds **2×** (i.e., sustained server error rate `> 1.0%`).
4. **Root-Cause Visibility:** Dashboard must expose per-service traffic breakdown, a dynamic `$service` filter variable, and underlying resource/saturation telemetry to pinpoint the primary bottleneck driving checkout timeouts.

## Required Deliverables
1. `checkout_platform_slo_remediated.json` — Updated Grafana dashboard JSON exported from Grafana.
2. `checkout_platform_slo_alerts.yaml` — Provisioning-ready Grafana Unified Alerting rules YAML exported from Grafana Alerting.
