#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 5.2 - SSH hardening (do NOT disable root login yet — that's in 11-lockdown.sh)

SSHD_CONFIG_DIR="/etc/ssh/sshd_config.d"

# CIS 5.2.1 - Ensure permissions on /etc/ssh are configured
chmod 755 /etc/ssh
chmod 600 /etc/ssh/ssh_host_*_key
chmod 644 /etc/ssh/ssh_host_*_key.pub

# CIS 5.2.2 - Ensure SSH Protocol is set to 2 (Protocol 1 was removed in OpenSSH 7.6)
# CIS 5.2.3 - Ensure SSH LogLevel is set to INFO
# CIS 5.2.4 - Ensure SSH root login is disabled (done in 11-lockdown.sh)
# CIS 5.2.5 - Ensure SSH PermitEmptyPasswords is disabled
# CIS 5.2.6 - Ensure SSH PermitUserEnvironment is disabled
# CIS 5.2.7 - Ensure SSH-only connection is used (disable .rhosts)
# CIS 5.2.8 - Ensure SSH Idle Timeout Interval is configured
# CIS 5.2.9 - Ensure SSH LoginGraceTime is set
# CIS 5.2.10 - Ensure SSH MaxAuthTries is set
# CIS 5.2.11 - Ensure SSH MaxStartups is configured
# CIS 5.2.12 - Ensure SSH MaxSessions is set
# CIS 5.2.13 - Disable X11 forwarding
# CIS 5.2.14 - Ensure only strong ciphers are used
# CIS 5.2.15 - Ensure only strong MACs are used
# CIS 5.2.16 - Ensure only strong KEX algorithms are used

cat > "$SSHD_CONFIG_DIR/hardening.conf" <<'EOF'
LogLevel INFO
# Intentionally prohibit-password (not "no") so Packer can SSH as root with a key
# during the build.  11-lockdown.sh writes 99-disable-root-login.conf, which sorts
# lexicographically before 'hardening.conf' (digits precede letters in ASCII)
# and wins via sshd's first-match semantics.
PermitRootLogin prohibit-password
PermitEmptyPasswords no
# Login keys come from two files (fini-infra #225). cloud-init keeps a list of
# key types it accepts in ssh_authorized_keys and drops any other entry without
# an error or a warning; ssh-mldsa44-ed25519 is not on it. A droplet's user data
# writes its keys to the second file with write_files instead, which takes any
# content. %u is the user name, so the file sits in the user's own .ssh
# directory; 01-users.sh creates that directory for deploy.
AuthorizedKeysFile .ssh/authorized_keys .ssh/authorized_keys.d/%u
PermitUserEnvironment no
IgnoreRhosts yes
HostbasedAuthentication no
ClientAliveInterval 300
ClientAliveCountMax 2
LoginGraceTime 60
MaxAuthTries 4
MaxStartups 10:30:60
MaxSessions 10
X11Forwarding no
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512,hmac-sha2-256
# Post-quantum key exchange first (OpenSSH 10.0+, installed from
# trixie-backports in 02-packages.sh), then the classic curves as
# fallbacks. OpenSSH 10 prefers these by default; naming them keeps a
# later change to the defaults from quietly dropping PQ from the image.
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256,curve25519-sha256@libssh.org,diffie-hellman-group16-sha512,diffie-hellman-group18-sha512
EOF

chmod 644 "$SSHD_CONFIG_DIR/hardening.conf"

sshd -t
systemctl reload sshd
