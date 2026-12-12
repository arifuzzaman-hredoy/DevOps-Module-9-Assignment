#!/bin/bash
# CodeDeploy AfterInstall: (re)install the systemd unit. The runtime env
# file /etc/bazarbd/backend.env is intentionally NOT touched here: it is
# created once at first boot by the Launch Template user_data (DB password
# from SSM + instance identity) and must survive application deployments.
set -euxo pipefail

id bazarbd >/dev/null 2>&1 || useradd --system --home-dir /opt/bazarbd --shell /sbin/nologin bazarbd
install -d -m 0755 /opt/bazarbd /etc/bazarbd
chown -R bazarbd:bazarbd /opt/bazarbd || true
# The copied binary can arrive mode 0644 (zip created on Windows loses the
# Unix exec bit, and appspec file mode is not honoured on OVERWRITE), which
# makes systemd fail with 203/EXEC Permission denied. Force exec here.
chmod 0755 /opt/bazarbd/bazarbd-backend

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
systemctl enable bazarbd-backend || true
# The CodeDeploy agent itself must be running for the next revision.
systemctl enable codedeploy-agent || true
ls -l /opt/bazarbd/bazarbd-backend /etc/bazarbd/backend.env
