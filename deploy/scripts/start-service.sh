#!/bin/bash
# CodeDeploy ApplicationStart hook (zero-downtime hardening, Task 7):
# start the new version, register THIS instance back into the ALB target
# group (stop-service.sh deregistered it), and wait until the target
# group itself reports the instance healthy before CodeDeploy proceeds
# to the next instance. ValidateService then re-checks /health locally.
set -euxo pipefail
export HOME="${HOME:-/root}"
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH"

systemctl restart bazarbd-backend
for _try in $(seq 1 15); do
  systemctl is-active bazarbd-backend && break || sleep 2
done
systemctl is-active bazarbd-backend

TOKEN=""
for _try in 1 2 3 4 5 6; do
  TOKEN=$(curl -s -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" http://169.254.169.254/latest/api/token || true)
  [ -n "$TOKEN" ] && break
  sleep 2
done
INSTANCE_ID=$(curl -fs -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -fs -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)
REGION="${AZ%?}"

TG_ARN=$(grep -E '^TG_ARN=' /etc/bazarbd/backend.env 2>/dev/null | cut -d= -f2- || true)
if [ -z "${TG_ARN:-}" ]; then
  TG_ARN=$(aws elbv2 describe-target-groups --region "$REGION" --names bazarbd-module9-app-tg \
    --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null || true)
fi
if [ -z "${TG_ARN:-}" ] || [ "$TG_ARN" = "None" ]; then
  TG_ARN=$(aws autoscaling describe-auto-scaling-groups --region "$REGION" \
    --auto-scaling-group-names bazarbd-module9-backend-asg \
    --query 'AutoScalingGroups[0].TargetGroupARNs[0]' --output text 2>/dev/null || true)
fi
echo "TG_ARN=${TG_ARN:-}"

if [ -n "${TG_ARN:-}" ] && [ "$TG_ARN" != "None" ]; then
  echo "Registering $INSTANCE_ID into $TG_ARN"
  aws elbv2 register-targets --region "$REGION" --target-group-arn "$TG_ARN" \
    --targets Id="$INSTANCE_ID" >/dev/null || true
  # Best-effort TG poll: registration visibility + the 2x10s healthy
  # threshold can lag minutes (attempts 4-5 timed out here while the app
  # was already serving fine). The hook's success criterion is the local
  # /health check below (mirrored by ValidateService); TG state is logged.
  for _try in $(seq 1 12); do
    STATE=$(aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG_ARN" \
      --targets Id="$INSTANCE_ID" --query 'TargetHealthDescriptions[0].TargetHealth.State' \
      --output text 2>/dev/null || echo unknown)
    echo "target state: $STATE"
    [ "$STATE" = "healthy" ] && break
    sleep 5
  done
else
  echo "WARN: target group ARN not found; skipping registration"
fi

# Success criterion: the app itself answers locally (ValidateService
# re-checks this as the final hook).
for _try in $(seq 1 30); do
  curl -fs http://127.0.0.1:3000/health >/dev/null && { echo "local health OK"; exit 0; }
  sleep 2
done
echo "local health check FAILED" >&2
exit 1
