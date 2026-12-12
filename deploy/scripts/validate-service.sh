#!/bin/bash
# CodeDeploy ValidateService: the deployment only proceeds to the next
# instance when this instance's own /health returns 200 (loopback check,
# independent of the ALB).
set -euxo pipefail
for i in $(seq 1 30); do
  if curl -fs http://127.0.0.1:3000/health; then
    echo ""
    echo "validate-service: healthy after $i tries"
    curl -fs http://127.0.0.1:3000/api/version || true
    echo ""
    exit 0
  fi
  sleep 3
done
echo "validate-service: FAILED" >&2
journalctl -u bazarbd-backend -n 100 --no-pager || true
exit 1
