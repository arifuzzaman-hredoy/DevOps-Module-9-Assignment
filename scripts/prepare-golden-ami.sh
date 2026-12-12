#!/bin/bash
# Run ON the builder instance (via SSH) immediately before
# `aws ec2 create-image`. Purpose: prove what is KEPT vs EXCLUDED in the
# Golden AMI (Task 2).
#
# KEPT (baked in): Amazon Linux 2023 OS + patches, Rust-built backend
#   binary (/opt/bazarbd/bazarbd-backend), systemd unit, bazarbd system
#   user, CodeDeploy agent (installed + enabled), AWS CLI, CA trust store.
# EXCLUDED (removed below): DB password / /etc/bazarbd/backend.env (secret,
#   recreated per-instance from SSM by Launch Template user_data), source
#   tree + cargo/rustup caches (~GBs, build-only), logs/journal, shell
#   history, SSH host keys (regenerated on first boot), cloud-init state
#   (cleaned so each ASG instance boots as a fresh machine), instance
#   identity files. The app service is DISABLED so it cannot start before
#   its per-instance env file exists.
set -euxo pipefail

systemctl stop bazarbd-backend || true
systemctl disable bazarbd-backend || true

# Secrets / environment-specific config
rm -f /etc/bazarbd/backend.env

# Build-only artefacts
rm -rf /opt/bazarbd/src
rm -rf /root/.cargo /root/.rustup /home/ec2-user/.cargo /home/ec2-user/.rustup
rm -rf /tmp/* /var/tmp/* 2>/dev/null || true

# Logs & history
history -c || true
rm -f /root/.bash_history /home/ec2-user/.bash_history
journalctl --vacuum-time=1s || true
find /var/log -type f -name "*.log" -exec truncate -s 0 {} \; 2>/dev/null || true
rm -f /var/log/bazarbd-builder.log

# Per-instance identity (regenerated on first boot by cloud-init)
rm -f /etc/ssh/ssh_host_*
rm -f /tmp/bazarbd-builder-ready
cloud-init clean --logs || cloud-init clean || true

echo "=== Golden AMI contents check ==="
ls -lh /opt/bazarbd/bazarbd-backend
systemctl is-enabled codedeploy-agent || true
systemctl is-enabled bazarbd-backend || echo "bazarbd-backend disabled (expected: user_data enables it)"
test ! -f /etc/bazarbd/backend.env && echo "backend.env absent (expected: no secrets baked in)"
df -h /
echo "PREPARED_FOR_AMI"
