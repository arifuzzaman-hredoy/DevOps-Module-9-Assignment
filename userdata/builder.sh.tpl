#!/bin/bash
# Golden-AMI builder bootstrap (Module 9, Task 2).
# Builds the Module 4 Rust backend, installs it as a systemd service with
# the CodeDeploy agent, and verifies /health. Secrets (DB password) are
# fetched from SSM at boot and are REMOVED again by
# scripts/prepare-golden-ami.sh before the AMI snapshot is taken.
set -euxo pipefail
# cloud-init scripts-user runs without HOME set; rustup/cargo need it.
export HOME="$${HOME:-/root}"
export REGION="${aws_region}"

log() { echo "[bazarbd-builder] $*"; }

# --- OS packages (gcc/cc are needed by the ring crate via sqlx rustls) ---
dnf install -y git gcc gcc-c++ make pkgconf-pkg-config openssl-devel tar jq ruby wget unzip

# --- AWS CLI v2 (present on AL2023 images, install defensively) ---
if ! command -v aws >/dev/null 2>&1; then
  curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp/awscli-install
  /tmp/awscli-install/aws/install --bin-dir /usr/local/bin --install-dir /usr/local/aws-cli
fi

# --- App user + dirs ---
id bazarbd >/dev/null 2>&1 || useradd --system --home-dir /opt/bazarbd --shell /sbin/nologin bazarbd
install -d -m 0755 /opt/bazarbd /etc/bazarbd

# --- Instance identity (IMDSv2, retried: metadata can lag very early boot) ---
TOKEN=""
for _try in 1 2 3 4 5 6 7 8; do
  TOKEN=$(curl -s -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" http://169.254.169.254/latest/api/token || true)
  [ -n "$TOKEN" ] && break
  sleep 3
done
[ -n "$TOKEN" ] || { log "FATAL: IMDSv2 token unavailable"; exit 1; }
INSTANCE_ID=$(curl -fs -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -fs -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)

# --- Runtime env file (SECRET: DB password from SSM SecureString) ---
DB_PASSWORD=""
for _try in $(seq 1 12); do
  DB_PASSWORD=$(aws ssm get-parameter --region "$REGION" --name "${db_password_parameter_name}" --with-decryption --query "Parameter.Value" --output text 2>/dev/null || true)
  [ -n "$DB_PASSWORD" ] && break
  sleep 5
done
[ -n "$DB_PASSWORD" ] || { log "FATAL: could not read DB password from SSM"; exit 1; }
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

# --- CodeDeploy agent (baked into the Golden AMI) ---
cd /tmp
wget -q "https://aws-codedeploy-$REGION.s3.$REGION.amazonaws.com/latest/install" -O codedeploy-install
chmod +x codedeploy-install
./codedeploy-install auto
systemctl enable codedeploy-agent || true

# --- Rust toolchain (minimal profile, stable) ---
if ! command -v cargo >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable --profile minimal
fi
export PATH="$HOME/.cargo/bin:$PATH"

# --- Swap (builder is free-tier t3.micro/1GiB: release build needs headroom) ---
if [ ! -f /swapfile ]; then
  fallocate -l 4G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=4096
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo "/swapfile none swap sw 0 0" >> /etc/fstab
fi
free -h || true
# Limit parallel rustc jobs so the 1GiB RAM (+swap) is not OOM-killed.
export CARGO_BUILD_JOBS=2

# --- Source (public repo) + release build ---
rm -rf /opt/bazarbd/src
git clone --depth 1 --branch "${github_branch}" "https://github.com/${github_repository}.git" /opt/bazarbd/src
cargo build --release --manifest-path /opt/bazarbd/src/app/backend/Cargo.toml
install -m 0755 /opt/bazarbd/src/app/backend/target/release/backend /opt/bazarbd/bazarbd-backend
chown -R bazarbd:bazarbd /opt/bazarbd

# --- systemd unit (same unit CodeDeploy lifecycle scripts install) ---
cat > /etc/systemd/system/bazarbd-backend.service <<'UNITEOF'
[Unit]
Description=BazarBD backend API (Module 4 Nexora/Rust, extended for Module 9)
After=network.target

[Service]
Type=simple
User=bazarbd
WorkingDirectory=/opt/bazarbd
EnvironmentFile=/etc/bazarbd/backend.env
ExecStart=/opt/bazarbd/bazarbd-backend
Restart=always
RestartSec=5
SyslogIdentifier=bazarbd-backend

[Install]
WantedBy=multi-user.target
UNITEOF

systemctl daemon-reload
systemctl enable --now bazarbd-backend codedeploy-agent || systemctl enable bazarbd-backend
systemctl restart bazarbd-backend || true

# --- Verify ---
for i in $(seq 1 60); do
  if curl -fs http://127.0.0.1:3000/health >/dev/null; then
    log "health OK after $i tries"
    break
  fi
  sleep 3
  if [ "$i" = "60" ]; then
    log "HEALTH CHECK FAILED - service status:"
    systemctl status bazarbd-backend --no-pager || true
    journalctl -u bazarbd-backend -n 100 --no-pager || true
    exit 1
  fi
done
curl -fs http://127.0.0.1:3000/api/version || true
echo "BUILDER_READY instance=$INSTANCE_ID az=$AZ" | tee /tmp/bazarbd-builder-ready
