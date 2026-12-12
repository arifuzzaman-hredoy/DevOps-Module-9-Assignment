#!/bin/bash
# CodeDeploy BeforeInstall: stop the service so the binary file can be
# replaced atomically by the Install step. The ALB target-group health
# check will mark this instance unhealthy while it is stopped; with
# CodeDeployDefault.OneAtATime + min/desired >= 2 the surviving instance
# keeps serving (zero downtime, Task 7).
set -euxo pipefail
systemctl stop bazarbd-backend || true
sleep 2
systemctl is-active bazarbd-backend && echo "still active (unexpected)" || echo "bazarbd-backend stopped"
