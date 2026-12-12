#!/bin/bash
# CodeDeploy ApplicationStart: start the new version.
set -euxo pipefail
systemctl restart bazarbd-backend
systemctl is-active bazarbd-backend
