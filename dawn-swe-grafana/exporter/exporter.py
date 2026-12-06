import math
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

BUCKETS = [0.025, 0.05, 0.1, 0.25, 0.4, 0.5, 1.0, 1.5, 2.5]

# Deterministic per-service / per-pod traffic profiles (req/sec per pod)
# payment-gateway: DB pool saturated at 96-98% -> 5% slow tail (1.1-1.4s) + ~1.8% 5xx
# checkout-api: cascading 3% slow tail (0.75-1.05s) + ~1.1% 5xx
# auth-svc: healthy 5xx (<0.08%), high 4xx (~4.2%) with periodic client retry blips
# inventory-svc: healthy across latency, errors, and DB pool
PROFILES = {
    ("payment-gateway", "payment-gateway-pod-a"): {
        "rps": 52.0,
        "err_5xx": 0.019,
        "err_4xx": 0.002,
        "fast_lat": 0.062,
        "tail_frac": 0.052,
        "tail_lat": 1.32,
        "pool_used": 49,
        "pool_max": 50,
        "mem_mb": 412,
    },
    ("payment-gateway", "payment-gateway-pod-b"): {
        "rps": 48.0,
        "err_5xx": 0.017,
        "err_4xx": 0.002,
        "fast_lat": 0.058,
        "tail_frac": 0.048,
        "tail_lat": 1.24,
        "pool_used": 48,
        "pool_max": 50,
        "mem_mb": 398,
    },
    ("checkout-api", "checkout-api-pod-a"): {
        "rps": 62.0,
        "err_5xx": 0.012,
        "err_4xx": 0.004,
        "fast_lat": 0.072,
        "tail_frac": 0.032,
        "tail_lat": 0.92,
        "pool_used": 19,
        "pool_max": 50,
        "mem_mb": 345,
    },
    ("checkout-api", "checkout-api-pod-b"): {
        "rps": 58.0,
        "err_5xx": 0.010,
        "err_4xx": 0.004,
        "fast_lat": 0.068,
        "tail_frac": 0.028,
        "tail_lat": 0.86,
        "pool_used": 17,
        "pool_max": 50,
        "mem_mb": 338,
    },
    ("auth-svc", "auth-svc-pod-a"): {
        "rps": 78.0,
        "err_5xx": 0.0006,
        "err_4xx": 0.044,
        "fast_lat": 0.034,
        "tail_frac": 0.004,
        "tail_lat": 0.14,
        "pool_used": 11,
        "pool_max": 50,
        "mem_mb": 210,
    },
    ("auth-svc", "auth-svc-pod-b"): {
        "rps": 72.0,
        "err_5xx": 0.0005,
        "err_4xx": 0.040,
        "fast_lat": 0.031,
        "tail_frac": 0.004,
        "tail_lat": 0.13,
        "pool_used": 9,
        "pool_max": 50,
        "mem_mb": 204,
    },
    ("inventory-svc", "inventory-svc-pod-a"): {
        "rps": 42.0,
        "err_5xx": 0.0005,
        "err_4xx": 0.0015,
        "fast_lat": 0.041,
        "tail_frac": 0.005,
        "tail_lat": 0.16,
        "pool_used": 13,
        "pool_max": 50,
        "mem_mb": 256,
    },
    ("inventory-svc", "inventory-svc-pod-b"): {
        "rps": 38.0,
        "err_5xx": 0.0004,
        "err_4xx": 0.0015,
        "fast_lat": 0.039,
        "tail_frac": 0.005,
        "tail_lat": 0.15,
        "pool_used": 11,
        "pool_max": 50,
        "mem_mb": 248,
    },
}

lock = threading.Lock()
state = {}
tick_num = 0

for key in PROFILES:
    state[key] = {
        "req_200": 0.0,
        "req_400": 0.0,
        "req_503": 0.0,
        "buckets": {b: 0.0 for b in BUCKETS},
        "inf": 0.0,
        "sum": 0.0,
        "pool_used": PROFILES[key]["pool_used"],
    }


def step_simulation():
    global tick_num
    while True:
        time.sleep(1.0)
        with lock:
            tick_num += 1
            wave = 1.0 + 0.06 * math.sin(tick_num / 15.0)
            # Periodic brief 4xx client retry spike on auth-svc every 45s (makes irate spiky!)
            auth_4xx_blip = 3.2 if (tick_num % 45) < 6 else 1.0

            for (svc, inst), cfg in PROFILES.items():
                st = state[(svc, inst)]
                n = cfg["rps"] * wave
                r5 = n * cfg["err_5xx"]
                r4 = n * cfg["err_4xx"] * (auth_4xx_blip if svc == "auth-svc" else 1.0)
                r2 = max(0.0, n - r5 - r4)

                st["req_200"] += r2
                st["req_400"] += r4
                st["req_503"] += r5

                n_tail = n * cfg["tail_frac"]
                n_fast = n - n_tail

                fast_lat = cfg["fast_lat"] * (1.0 + 0.05 * math.cos(tick_num / 11.0))
                tail_lat = cfg["tail_lat"] * (1.0 + 0.04 * math.sin(tick_num / 13.0))

                for b in BUCKETS:
                    if fast_lat <= b:
                        st["buckets"][b] += n_fast
                    if tail_lat <= b:
                        st["buckets"][b] += n_tail
                st["inf"] += n
                st["sum"] += (n_fast * fast_lat) + (n_tail * tail_lat)

                # Subtle realistic pool jitter (payment-gateway stays pegged 47-50/50)
                jitter = int(round(math.sin(tick_num / 9.0 + len(inst))))
                st["pool_used"] = max(1, min(cfg["pool_max"], cfg["pool_used"] + jitter))


def render_metrics() -> str:
    lines = [
        "# HELP http_requests_total Total HTTP requests processed by service and status code",
        "# TYPE http_requests_total counter",
    ]
    with lock:
        for (svc, inst), st in state.items():
            lines.append(f'http_requests_total{{service="{svc}",instance="{inst}",status="200"}} {st["req_200"]:.2f}')
            lines.append(f'http_requests_total{{service="{svc}",instance="{inst}",status="400"}} {st["req_400"]:.2f}')
            lines.append(f'http_requests_total{{service="{svc}",instance="{inst}",status="503"}} {st["req_503"]:.2f}')

        lines.append("# HELP http_request_duration_seconds HTTP request duration histogram in seconds")
        lines.append("# TYPE http_request_duration_seconds histogram")
        for (svc, inst), st in state.items():
            for b in BUCKETS:
                lines.append(
                    f'http_request_duration_seconds_bucket{{service="{svc}",instance="{inst}",le="{b}"}} {st["buckets"][b]:.2f}'
                )
            lines.append(
                f'http_request_duration_seconds_bucket{{service="{svc}",instance="{inst}",le="+Inf"}} {st["inf"]:.2f}'
            )
            lines.append(f'http_request_duration_seconds_sum{{service="{svc}",instance="{inst}"}} {st["sum"]:.4f}')
            lines.append(f'http_request_duration_seconds_count{{service="{svc}",instance="{inst}"}} {st["inf"]:.2f}')

        lines.append("# HELP db_pool_connections_in_use Active database connections currently checked out")
        lines.append("# TYPE db_pool_connections_in_use gauge")
        for (svc, inst), st in state.items():
            lines.append(f'db_pool_connections_in_use{{service="{svc}",instance="{inst}"}} {st["pool_used"]}')

        lines.append("# HELP db_pool_connections_max Configured maximum database connection pool size")
        lines.append("# TYPE db_pool_connections_max gauge")
        for (svc, inst), cfg in PROFILES.items():
            lines.append(f'db_pool_connections_max{{service="{svc}",instance="{inst}"}} {cfg["pool_max"]}')

        lines.append("# HELP process_resident_memory_bytes Resident memory size in bytes")
        lines.append("# TYPE process_resident_memory_bytes gauge")
        for (svc, inst), cfg in PROFILES.items():
            mem_bytes = int(cfg["mem_mb"] * 1024 * 1024)
            lines.append(f'process_resident_memory_bytes{{service="{svc}",instance="{inst}"}} {mem_bytes}')

    return "\n".join(lines) + "\n"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/metrics":
            body = render_metrics().encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"ok\n")

    def log_message(self, format, *args):
        return


if __name__ == "__main__":
    t = threading.Thread(target=step_simulation, daemon=True)
    t.start()
    HTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
