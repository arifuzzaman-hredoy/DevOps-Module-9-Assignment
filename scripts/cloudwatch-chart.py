"""Task 5 evidence: export ASG CPU + instance-count metrics from
CloudWatch and plot one chart showing CPU rising -> scale-out ->
load stops -> scale-in. Usage:
  python scripts/cloudwatch-chart.py <region> <asg-name> <out.png> <minutes-back>
Requires `aws cloudwatch get-metric-data` via CLI (operator credentials).
"""
import json
import subprocess
import sys
from datetime import datetime, timedelta, timezone

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

region, asg_name, out_png = sys.argv[1], sys.argv[2], sys.argv[3]
minutes_back = int(sys.argv[4]) if len(sys.argv) > 4 else 45
end = datetime.now(timezone.utc)
start = end - timedelta(minutes=minutes_back)


def metric(namespace, metric_name, dimensions, stat="Average"):
    query = [{
        "Id": "m1", "MetricStat": {
            "Metric": {"Namespace": namespace, "MetricName": metric_name,
                       "Dimensions": dimensions},
            "Period": 60, "Stat": stat},
    }]
    cmd = ["aws", "cloudwatch", "get-metric-data", "--region", region,
           "--start-time", start.isoformat(), "--end-time", end.isoformat(),
           "--metric-data-queries", json.dumps(query), "--output", "json"]
    data = json.loads(subprocess.run(cmd, capture_output=True, text=True, check=True).stdout)
    r = data["MetricDataResults"][0]
    return r["Timestamps"], r["Values"]


cpu_ts, cpu = metric("AWS/EC2", "CPUUtilization",
                     [{"Name": "AutoScalingGroupName", "Value": asg_name}])
sz_ts, size = metric("AWS/AutoScaling", "GroupDesiredCapacity",
                     [{"Name": "AutoScalingGroupName", "Value": asg_name}], stat="Maximum")

fig, ax1 = plt.subplots(figsize=(14, 6), dpi=150)
ax1.plot(cpu_ts, cpu, marker="o", color="#c0392b", label="ASG average CPU %")
ax1.axhline(50, color="#c0392b", linestyle="--", linewidth=1)
ax1.text(cpu_ts[0], 52, "Target Tracking target = 50%", color="#c0392b", fontsize=10)
ax1.set_ylabel("CPUUtilization (%)", color="#c0392b")
ax1.set_title(f"Task 5 – Load test lifecycle for {asg_name}\nCPU rise -> scale-out -> load stops -> scale-in")
ax1.grid(True, alpha=0.3)
ax2 = ax1.twinx()
ax2.plot(sz_ts, size, marker="s", color="#2471a3", label="Desired capacity")
ax2.set_ylabel("GroupDesiredCapacity (instances)", color="#2471a3")
ax2.set_ylim(0, max(size + [4]) + 1)
fig.autofmt_xdate(rotation=25)
fig.tight_layout()
fig.savefig(out_png)
print(f"wrote {out_png}: {len(cpu)} CPU points, max CPU={max(cpu or [0]):.1f}%, size range {min(size or [0])}..{max(size or [0])}")
