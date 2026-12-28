#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 5.2.4 - Disable root SSH login
# No script after this one may restart or reload sshd. The next start of sshd
# enforces this file, and from then on no one can log in as root. Packer's
# later provisioners (12-cloud-init-clean.sh, 99-sanity-check.sh) still connect
# as root, because the running sshd keeps the configuration it started with.

SSHD_CONFIG_DIR="/etc/ssh/sshd_config.d"

cat > "$SSHD_CONFIG_DIR/99-disable-root-login.conf" <<'EOF'
PermitRootLogin no
PasswordAuthentication no
EOF

chmod 644 "$SSHD_CONFIG_DIR/99-disable-root-login.conf"

# Do NOT restart sshd here — Packer still needs its connection.
# The sanity check script (99-sanity-check.sh) verifies sshd is active.
# sshd will pick up the new config on next service start.
