#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 4.2 - Configure fail2ban

JAIL_LOCAL="/etc/fail2ban/jail.local"

# Trusted admin IPs (fini-infra #213): addresses fail2ban must never
# ban, so one refused root login does not lock an admin out of a box
# they are allowed into. `just packer-build` reads the list from
# 1Password and passes it as the Packer variable trusted_admin_ips
# (comma- or space-separated). This repo is public, so the addresses
# never appear in code. With no list, no ignoreip line is written and
# fail2ban behaves as it did before #213.
#
# Validate before writing: fail2ban treats an entry it cannot parse as
# a host name to look up, so a typo would silently never match
# anything, on a droplet long after the build.
IGNOREIP=""
if [[ -n "${TRUSTED_ADMIN_IPS:-}" ]]; then
    read -ra trusted_ips <<< "${TRUSTED_ADMIN_IPS//,/ }"
    entry_no=0
    for ip in "${trusted_ips[@]}"; do
        entry_no=$((entry_no + 1))
        # An IP address with an optional prefix length, parsed by Python's
        # standard library. fail2ban itself runs on this interpreter.
        if ! python3 - "$ip" <<'PY'
import ipaddress
import sys

try:
    ipaddress.ip_network(sys.argv[1], strict=False)
except ValueError:
    sys.exit(1)
PY
        then
            # Positions only: the list is sensitive and the build log
            # is not the place for the addresses themselves.
            echo "ERROR: trusted_admin_ips entry ${entry_no} of ${#trusted_ips[@]} is not an IP address or CIDR range" >&2
            exit 1
        fi
    done
    IGNOREIP="127.0.0.1/8 ::1 ${trusted_ips[*]}"
fi

cat > "$JAIL_LOCAL" <<'EOF'
[DEFAULT]
bantime = 900
findtime = 600
maxretry = 5
backend = systemd
banaction = ufw
EOF
# Appended rather than templated into the heredoc, so the rest of the
# file stays literal and no future $ or backtick in it gets expanded.
if [[ -n "$IGNOREIP" ]]; then
    printf 'ignoreip = %s\n' "$IGNOREIP" >> "$JAIL_LOCAL"
fi
# The sshd jail takes its thresholds from [DEFAULT]: five failures within
# ten minutes ban the source IP for fifteen minutes (fini-infra #220). It
# used to allow three, which was harsh on a key-only image. For a user who
# exists, the stock filter counts a refused root login that signed with a
# key in root's authorized_keys, and a connection that ran out of auth
# tries, so a few typos inside one window took the whole source IP
# offline, and the ufw reject made that look like sshd was down. A lower
# limit buys little here, since a key cannot be guessed like a password.
# 99-sanity-check.sh fails the build unless the jail reports this maxretry,
# and the README states it too, so change all three together.
cat >> "$JAIL_LOCAL" <<'EOF'

[sshd]
enabled = true
port = ssh
filter = sshd
EOF

chmod 644 "$JAIL_LOCAL"

# -t loads the configuration and exits non-zero on a syntax error.
fail2ban-client -t

# The package starts fail2ban when it is installed, so a server is probably
# already running with the default configuration and `enable --now` would
# be a no-op. Restart so the running server reflects jail.local right away:
# the sanity check reads the live jail. A droplet built from the snapshot
# starts fresh and picks the file up on its own.
systemctl enable fail2ban
systemctl restart fail2ban
