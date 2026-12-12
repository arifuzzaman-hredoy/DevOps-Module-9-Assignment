#!/bin/bash
# ASG instance first-boot (runs from the Launch Template user_data).
# The Golden AMI deliberately contains NO secrets (see
# scripts/prepare-golden-ami.sh), so this script rebuilds the runtime env
# file for THIS instance: DB password from SSM + IMDS identity, then
# enables/starts the baked-in systemd service and CodeDeploy agent.
set -euxo pipefail
export REGION="${aws_region}"

TOKEN=$(curl -fsX PUT -H "X-aws-ec2-metadata-document-version-tokens-ttl-seconds: 21600" http://169.254.169.254/latest/api/token)
INSTANCE_ID=$(curl -fs -H "X-aws-ec2-metadata-document-version-tokens: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -fs -H "X-aws-ec2-metadata-document-version-tokens: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)

DB_PASSWORD=$(aws ssm get-parameter --region "$REGION" --name "${db_password_parameter_name}" --with-decryption --query "Parameter.Value" --output text)
install -d -m 0700 /etc/bazarbd
umask 077
cat > /etc/bazarbd/backend.env <<ENVEOF
DB_HOST=${db_host}
DB_PORT=${db_port}
DB_NAME=${db_name}
DB_USER=${db_username}
DB_PASSWORD=$DB_PASSWORD
DB_SSL_MODE=prefer
APP_ENV=production
SESSION_COOKIE_NAME=nexora_session
SESSION_COOKIE_SECURE=true
SESSION_TTL_HOURS=24
TRUST_PROXY_HEADERS=true
INSTANCE_ID=$INSTANCE_ID
AWS_AZ=$AZ
ENVEOF
chmod 600 /etc/bazarbd/backend.env
unset DB_PASSWORD

systemctl daemon-reload
systemctl enable --now codedeploy-agent || true
systemctl enable bazarbd-backend
systemctl restart bazarbd-backend

for i in $(seq 1 60); do
  if curl -fs http://127.0.0.1:3000/health >/dev/null; then
    echo "HEALTHY instance=$INSTANCE_ID az=$AZ try=$i"
    exit 0
  fi
  sleep 3
done
echo "HEALTH CHECK FAILED instance=$INSTANCE_ID" >&2
journalctl -u bazarbd-backend -n 100 --no-pager || true
exit 1
