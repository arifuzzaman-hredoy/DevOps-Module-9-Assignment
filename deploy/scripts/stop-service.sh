#!/bin/bash
# CodeDeploy BeforeInstall hook (zero-downtime hardening, Task 7):
#  1. Deregister THIS instance from the ALB target group and wait until
#     it is drained/unused, so the ALB stops routing to it BEFORE the
#     app stops. Without this step there is a ~10-20s window (two failed
#     health checks) where the ALB still routes to the stopping instance
#     and clients see 502s - attempt 1 of the Task 7 proof measured
#     exactly that (8 failed probes).
#  2. Only then stop the service and replace the binary.
# The surviving instance(s) keep serving throughout (OneAtATime).
set -euxo pipefail
export HOME="${HOME:-/root}"
# CodeDeploy agent hooks run with a minimal PATH; the AWS CLI lives in
# /usr/local/bin on this image - without this the elbv2 calls silently
# fail (discovery falls through) and the instance stops without draining.
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH"

# --- Instance identity + target group (IMDSv2) ---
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
  # Fallback: the ASG attachment knows its target group.
  TG_ARN=$(aws autoscaling describe-auto-scaling-groups --region "$REGION" \
    --auto-scaling-group-names bazarbd-module9-backend-asg \
    --query 'AutoScalingGroups[0].TargetGroupARNs[0]' --output text 2>/dev/null || true)
fi
echo "TG_ARN=${TG_ARN:-}"

if [ -n "${TG_ARN:-}" ] && [ "$TG_ARN" != "None" ]; then
  echo "Deregistering $INSTANCE_ID from $TG_ARN"
  aws elbv2 deregister-targets --region "$REGION" --target-group-arn "$TG_ARN" \
    --targets Id="$INSTANCE_ID" >/dev/null || true
  # Let the deregistration propagate to all ALB nodes and in-flight
  # connections drain (TG deregistration_delay=30s) while this instance
  # is still serving. Attempts with 5s/10s settles still produced 1-2
  # 502 probes at the stop instant (LB propagation race), so wait out
  # the full deregistration delay before stopping the service.
  sleep 30
  for _try in $(seq 1 12); do
    STATE=$(aws elbv2 describe-target-health --region "$REGION" --target-group-arn "$TG_ARN" \
      --targets Id="$INSTANCE_ID" --query 'TargetHealthDescriptions[0].TargetHealth.State' \
      --output text 2>/dev/null || echo unknown)
    echo "target state: $STATE"
    # unknown = target no longer listed by describe-target-health, i.e.
    # fully deregistered - ALB has already stopped routing to it.
    case "$STATE" in drained|unused|unknown) break ;; esac
    sleep 5
  done
else
  echo "WARN: target group ARN not found; falling back to plain stop"
fi

systemctl stop bazarbd-backend || true
sleep 2
systemctl is-active bazarbd-backend && echo "still active (unexpected)" || echo "bazarbd-backend stopped"
