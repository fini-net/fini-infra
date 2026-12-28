#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 1.1 - Create deploy user with sudo access
DEPLOY_USER="deploy"

if ! id "$DEPLOY_USER" &>/dev/null; then
    adduser --disabled-password --gecos "Deploy user" "$DEPLOY_USER"
fi

# CIS 1.3 - NOPASSWD sudo for deploy user
# NOTE: NOPASSWD: ALL is used for deployment automation convenience.
# The deploy user is SSH key-only (no password auth), so the security
# boundary is SSH key protection rather than sudo scoping.
cat > /etc/sudoers.d/"$DEPLOY_USER" <<EOF
$DEPLOY_USER ALL=(ALL) NOPASSWD: ALL
EOF
chmod 440 /etc/sudoers.d/"$DEPLOY_USER"
visudo -c

# CIS 1.1 - SSH key-only access for deploy user
DEPLOY_HOME=$(getent passwd "$DEPLOY_USER" | cut -d: -f6)
mkdir -p "$DEPLOY_HOME/.ssh"
chmod 700 "$DEPLOY_HOME/.ssh"

# The second file sshd reads login keys from (03-ssh-hardening.sh). The keys
# baked into authorized_keys stay there; a droplet's own keys go in this
# directory, written by its user data (fini-infra #225).
mkdir -p "$DEPLOY_HOME/.ssh/authorized_keys.d"
chmod 700 "$DEPLOY_HOME/.ssh/authorized_keys.d"

# Inject the deploy public key from Packer variable (required — without it the image is inaccessible)
if [[ -z "${DEPLOY_PUBLIC_KEY:-}" ]]; then
    echo "ERROR: DEPLOY_PUBLIC_KEY is empty — deploy user will have no SSH access" >&2
    exit 1
fi
echo "$DEPLOY_PUBLIC_KEY" > "$DEPLOY_HOME/.ssh/authorized_keys"
chmod 600 "$DEPLOY_HOME/.ssh/authorized_keys"
chown -R "$DEPLOY_USER:$DEPLOY_USER" "$DEPLOY_HOME/.ssh"
