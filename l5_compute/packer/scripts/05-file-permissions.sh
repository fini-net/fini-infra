#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 1.1 - Secure file permissions and ownership

# CIS 1.1.2 - Ensure /tmp is configured (separate mount with nodev/noexec/nosuid)
# Check if /tmp is mounted with the required options; if not, set up a hardened mount unit
if ! findmnt -n -o OPTIONS /tmp 2>/dev/null | grep -qE '(^|,)noexec(,|$)'; then
    if [[ -f /usr/lib/systemd/system/tmp.mount ]]; then
        # Use a drop-in rather than copying and sed-patching the vendor unit,
        # so the override survives future Debian/systemd updates that may
        # reorder or change the vendor Options line.
        mkdir -p /etc/systemd/system/tmp.mount.d
        cat > /etc/systemd/system/tmp.mount.d/hardening.conf <<'EOF'
[Mount]
Options=mode=1777,strictatime,nosuid,nodev,noexec
EOF
        systemctl daemon-reload
        # Debian 13 mounts /tmp as tmpfs from a static tmp.mount (no
        # [Install] section), which `systemctl enable` refuses; Debian 12
        # ships the unit disabled, where enabling it is what mounts /tmp
        # at boot. Enable only what is disabled.
        if [[ "$(systemctl is-enabled tmp.mount 2>/dev/null || true)" == "disabled" ]]; then
            systemctl enable tmp.mount
        fi
        # The drop-in takes effect the next time the unit mounts /tmp,
        # which for a droplet built from the snapshot is its first boot.
        # Remounting during the build would put Packer's own uploads
        # on a noexec filesystem. While the unit is running, systemd
        # reports the live mount's options rather than the unit's, so
        # the merged options cannot be read here; verify instead that
        # systemd attached the drop-in to the unit.
        grep -q '/tmp\.mount\.d/hardening\.conf' <<< "$(systemctl show -P DropInPaths tmp.mount)" || {
            echo "ERROR: tmp.mount drop-in is not attached to the unit" >&2
            exit 1
        }
    else
        echo "WARNING: /usr/lib/systemd/system/tmp.mount not found — skipping /tmp hardening" >&2
    fi
fi

# CIS 1.1.4 - Ensure noexec on /dev/shm
# Check if /dev/shm is mounted with the required options; if not, set up a hardened mount unit
if ! findmnt -n -o OPTIONS /dev/shm 2>/dev/null | grep -qE '(^|,)noexec(,|$)'; then
    cat > /etc/systemd/system/dev-shm.mount <<'EOF'
[Unit]
Description=Memory filesystem on /dev/shm

[Mount]
What=tmpfs
Where=/dev/shm
Type=tmpfs
Options=defaults,noexec,nosuid,nodev

[Install]
WantedBy=local-fs.target
EOF
    systemctl daemon-reload
    systemctl enable dev-shm.mount
fi

# CIS 1.1.7 - Ensure sticky bit on world-writable directories
df --local -Pk | awk '{if (NR!=1) print $6}' | while read -r dir; do
    find "$dir" -xdev -type d -perm -0002 -exec chmod o+t {} \; 2>/dev/null || true
done

# CIS 1.7 - Configure login banners
cat > /etc/issue.net <<'EOF'
*******************************************************************
*  WARNING: Unauthorized access to this system is prohibited.     *
*  All connections are monitored and recorded.                    *
*  Disconnect IMMEDIATELY if you are not an authorized user.      *
*******************************************************************
EOF

cp /etc/issue.net /etc/issue
chmod 644 /etc/issue /etc/issue.net

# CIS 1.7.1 - Ensure message of the day is configured
cat > /etc/motd <<'EOF'
*******************************************************************
*  This system is for authorized use only.                        *
*  All activity is monitored and recorded.                        *
*******************************************************************
EOF
chmod 644 /etc/motd

# CIS 1.8 - Ensure system-wide crypto policy uses full FIPS or future
# (Debian doesn't have a system-wide crypto policy like RHEL, skip)

# CIS 4.1 - Ensure permissions on /etc/passwd are 644
chmod 644 /etc/passwd

# CIS 4.1 - Ensure permissions on /etc/shadow are 600
chmod 600 /etc/shadow

# CIS 4.1 - Ensure permissions on /etc/group are 644
chmod 644 /etc/group

# CIS 4.1 - Ensure permissions on /etc/gshadow are 600
chmod 600 /etc/gshadow

# CIS 4.1 - Ensure permissions on /etc/passwd- are 644
[[ -f /etc/passwd- ]] && chmod 644 /etc/passwd-

# CIS 4.1 - Ensure permissions on /etc/shadow- are 600
[[ -f /etc/shadow- ]] && chmod 600 /etc/shadow-

# CIS 4.1 - Ensure permissions on /etc/group- are 644
[[ -f /etc/group- ]] && chmod 644 /etc/group-

# CIS 4.1 - Ensure permissions on /etc/gshadow- are 600
[[ -f /etc/gshadow- ]] && chmod 600 /etc/gshadow-

# CIS 4.2 - Ensure no duplicate UIDs exist
awk -F: '++a[$3]>1{print $3}' /etc/passwd | while read -r uid; do
    echo "WARNING: Duplicate UID found: $uid"
done

# CIS 4.5 - Ensure default user umask is 027 or more restrictive
sed -i 's/^UMASK\s\+.*/UMASK 027/' /etc/login.defs
sed -i 's/^USERGROUPS_ENAB\s\+.*/USERGROUPS_ENAB yes/' /etc/login.defs

# CIS 5.4.4 - Ensure default shell for new users is not bash
# Skipped: deploy automation assumes bash as the default interactive shell for new
# users. Switching to a more restrictive default (e.g. /bin/sh) would break
# provisioning scripts and operator expectations. Accept this residual risk per
# project decision; mitigate via the locked-down sudoers entry for the deploy
# user (see 01-users.sh) and the absence of general interactive logins.
