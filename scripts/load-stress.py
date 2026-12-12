"""Task 5 load generator (fallback / companion to `hey`).

Hammers GET /api/stress?seconds=2 with fixed concurrency for a fixed
duration so backend CPU pegs at 100% and the CPU target-tracking policy
scales the ASG out, then scales back in after the load stops.
Usage: python scripts/load-stress.py <alb-base-url> <seconds> <concurrency>
"""
import concurrent.futures
import sys
import time
import urllib.request
import urllib.error

base = sys.argv[1].rstrip("/")
seconds = int(sys.argv[2]) if len(sys.argv) > 2 else 90
concurrency = int(sys.argv[3]) if len(sys.argv) > 3 else 20
url = f"{base}/api/stress?seconds=2"
end = time.time() + seconds
stats = {"ok": 0, "fail": 0}


def hit(_):
    while time.time() < end:
        try:
            with urllib.request.urlopen(url, timeout=30) as r:
                r.read()
                stats["ok"] += 1
        except Exception as e:  # noqa: BLE001 - evidence tool: count, don't crash
            stats["fail"] += 1
            print(f"request failed: {e}", flush=True)


print(f"load-stress start url={url} seconds={seconds} concurrency={concurrency}")
t0 = time.time()
with concurrent.futures.ThreadPoolExecutor(max_workers=concurrency) as ex:
    list(ex.map(hit, range(concurrency)))
print(f"load-stress done elapsed={time.time()-t0:.1f}s ok={stats['ok']} fail={stats['fail']}")
