#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Sanity check — verify the hardened image is functional
# This is the final Packer provisioner. If any check fails, the build fails.

# Verify the hardening config is syntactically valid for next boot
sshd -t

# sshd -t only validates syntax — it does NOT verify the effective values
# of PasswordAuthentication / PermitRootLogin. If a base-image
# /etc/ssh/sshd_config ever stops Including sshd_config.d/*.conf (or includes
# it before a hardcoded legacy setting), the snapshot would ship with password
# auth or root login still active and the syntax check above would still pass.
# Assert the resolved effective values explicitly. Capture sshd -T once so
# both checks observe the same config snapshot (a concurrent daemon reload
# between two separate sshd -T invocations could otherwise let one check pass
# and the other fail against different effective states).
SSHD_EFFECTIVE=$(sshd -T)
grep -qi '^passwordauthentication no' <<< "$SSHD_EFFECTIVE" || {
    echo "ERROR: effective PasswordAuthentication is not 'no'" >&2
    exit 1
}
grep -qi '^permitrootlogin no' <<< "$SSHD_EFFECTIVE" || {
    echo "ERROR: effective PermitRootLogin is not 'no'" >&2
    exit 1
}

# Post-quantum SSH (fini-infra #214). The effective key exchange has to
# start with a post-quantum algorithm (our own KexAlgorithms pin used to
# drop the one OpenSSH prefers), and sshd has to accept ML-DSA login keys,
# which needs the OpenSSH from backports installed in 02-packages.sh.
grep -qi '^kexalgorithms mlkem768x25519-sha256,' <<< "$SSHD_EFFECTIVE" || {
    echo "ERROR: effective KexAlgorithms does not start with mlkem768x25519-sha256" >&2
    exit 1
}
PUBKEY_ALGOS=$(grep -i '^pubkeyacceptedalgorithms ' <<< "$SSHD_EFFECTIVE" | cut -d' ' -f2-)
# Exact element match in the comma-separated list.
[[ ",${PUBKEY_ALGOS}," == *",ssh-mldsa44-ed25519,"* ]] || {
    echo "ERROR: effective PubkeyAcceptedAlgorithms does not accept ssh-mldsa44-ed25519" >&2
    exit 1
}

# Login keys from user data (fini-infra #225). sshd has to read the second
# file, which a droplet's user data writes with cloud-init's write_files:
# ssh_authorized_keys drops key types cloud-init does not know, ML-DSA among
# them. sshd refuses a key in a directory other users can write to, so the
# directory 01-users.sh makes for deploy has to be deploy's own and closed.
AUTH_KEYS_FILES=$(grep -i '^authorizedkeysfile ' <<< "$SSHD_EFFECTIVE" | cut -d' ' -f2-)
[[ "$AUTH_KEYS_FILES" == ".ssh/authorized_keys .ssh/authorized_keys.d/%u" ]] || {
    echo "ERROR: effective AuthorizedKeysFile is '${AUTH_KEYS_FILES}', expected the image's keys and .ssh/authorized_keys.d/%u" >&2
    exit 1
}
DEPLOY_HOME=$(getent passwd deploy | cut -d: -f6)
DEPLOY_KEYS_DIR="$DEPLOY_HOME/.ssh/authorized_keys.d"
[[ "$(stat -c '%U:%G %a' "$DEPLOY_KEYS_DIR" 2>/dev/null)" == "deploy:deploy 700" ]] || {
    echo "ERROR: $DEPLOY_KEYS_DIR is not owned by deploy with mode 700; sshd would not trust keys in it" >&2
    exit 1
}

# fail2ban (fini-infra #213): every trusted admin IP must be in the sshd
# jail's ignore list. 08-fail2ban.sh already ran the configuration test.
# The list is sensitive, so the failure message reports no addresses.
# The server was restarted moments ago (08-fail2ban.sh); give it a moment
# to answer before asking, for this check and the two after it. A server
# that never answers is reported here, rather than as a bare failure of
# the next command.
fail2ban_answered=false
for _ in 1 2 3 4 5 6 7 8 9 10; do
    if fail2ban-client ping &>/dev/null; then
        fail2ban_answered=true
        break
    fi
    sleep 1
done
[[ "$fail2ban_answered" == true ]] || {
    echo "ERROR: fail2ban did not answer within 10 seconds of the restart in 08-fail2ban.sh" >&2
    exit 1
}
if [[ -n "${TRUSTED_ADMIN_IPS:-}" ]]; then
    read -ra trusted_ips <<< "${TRUSTED_ADMIN_IPS//,/ }"
    # fail2ban-client prints a heading and one address per line, for
    # example `|- 127.0.0.1/8`. Turn every character that cannot be part of
    # an address into a comma, then match each IP as a whole element (never
    # as a substring of a longer address). The pattern must live in a
    # variable: written inline, bash ends the pattern at the slash.
    non_address_chars='[^0-9a-fA-F.:/]'
    effective_ignoreip=$(fail2ban-client get sshd ignoreip)
    effective_ignoreip=",${effective_ignoreip//$non_address_chars/,},"
    for ip in "${trusted_ips[@]}"; do
        [[ "$effective_ignoreip" == *",${ip},"* ]] || {
            echo "ERROR: a trusted admin IP is missing from the sshd jail's ignoreip list" >&2
            exit 1
        }
    done
fi

# fail2ban (fini-infra #220): the sshd jail has to see the lines a refused
# login produces. Since OpenSSH 9.8 a separate process handles each
# connection and writes them, so the jail's journal match has to select
# what that process writes. The match in effect is the one Debian sets for
# the jail in /etc/fail2ban/jail.d/defaults-debian.conf: the ssh.service unit
# or the sshd process. The sshd filter's own match, which also names
# sshd-session, never reaches the jail, as a setting on the jail overrides
# the filter's. Rather than trust either wording, this asks the journal
# about a real entry: the login Packer just made for this script. Its boot
# ID, PID and timestamp identify that entry alone, and the jail's match has
# to select it. journalctl needs --merge because 12-cloud-init-clean.sh has
# reset the machine ID, which leaves journalctl's default view of this
# machine empty.
LOGIN_ENTRY=$(journalctl --merge --grep='Accepted publickey for root' -n 1 --no-pager -q -o json 2>/dev/null) || LOGIN_ENTRY=""
login_fingerprint=""
if [[ -n "$LOGIN_ENTRY" ]]; then
    login_fingerprint=$(python3 -c '
import json, sys
entry = json.loads(sys.stdin.readline())
print("_BOOT_ID=%s _PID=%s _SOURCE_REALTIME_TIMESTAMP=%s" % (
    entry["_BOOT_ID"], entry["_PID"], entry["_SOURCE_REALTIME_TIMESTAMP"]))
' <<< "$LOGIN_ENTRY") || login_fingerprint=""
fi
[[ -n "$login_fingerprint" ]] || {
    echo "ERROR: could not find the journal entry of the SSH login Packer just made" >&2
    exit 1
}
read -ra login_fields <<< "$login_fingerprint"
JOURNAL_MATCH=$(fail2ban-client get sshd journalmatch | tail -n +2)
login_selected=false
while IFS= read -r match_group; do
    read -ra match_terms <<< "$match_group"
    # Conditions on different fields combine, as in the journal itself, so
    # the entry's own fields narrow each group of the match to that entry.
    if [[ ${#match_terms[@]} -gt 0 ]] \
        && [[ -n "$(journalctl --merge "${match_terms[@]}" "${login_fields[@]}" -n 1 --no-pager -q -o cat 2>/dev/null)" ]]; then
        login_selected=true
        break
    fi
done <<< "${JOURNAL_MATCH// + /$'\n'}"
[[ "$login_selected" == true ]] || {
    echo "ERROR: the sshd jail's journal match (${JOURNAL_MATCH//[$'\n']/ + }) does not select the journal entry of an SSH login, so fail2ban would never see a refused login" >&2
    exit 1
}

# The jail has no maxretry of its own: it takes the value that
# 08-fail2ban.sh writes in [DEFAULT], currently 5. That script, this check
# and the README each state the number, so change all three together.
effective_maxretry=$(fail2ban-client get sshd maxretry)
[[ "$effective_maxretry" == 5 ]] || {
    echo "ERROR: the sshd jail's maxretry is ${effective_maxretry}, expected 5" >&2
    exit 1
}

# CIS 1.1.2 - /tmp must be noexec. 05-file-permissions.sh adds the option
# to the tmp.mount drop-in; it takes effect when the unit next mounts
# /tmp (the first boot of a droplet built from the snapshot). A running
# mount unit reports the live mount's options, not the unit's, so until
# then the best available proof is that systemd attached the drop-in.
tmp_mount_options=$(findmnt -n -o OPTIONS /tmp 2>/dev/null || true)
if [[ "$tmp_mount_options" != *noexec* ]] \
    && ! grep -q '/tmp\.mount\.d/hardening\.conf' <<< "$(systemctl show -P DropInPaths tmp.mount)"; then
    echo "ERROR: /tmp is not noexec and the tmp.mount drop-in that would mount it that way is missing" >&2
    exit 1
fi

# CIS 3.2.8 - Reverse-path filtering has to be strict (1) where it takes
# effect: on each interface. The kernel uses the looser of the "all" value
# and an interface's own value, and Debian 13's systemd sets every interface
# to loose (2) before 04-sysctl.sh is applied, so a correct "all" value by
# itself proves nothing.
rp_filter_loose=""
for rp_filter_file in /proc/sys/net/ipv4/conf/*/rp_filter; do
    interface=${rp_filter_file#/proc/sys/net/ipv4/conf/}
    interface=${interface%/rp_filter}
    [[ "$(cat "$rp_filter_file")" == 1 ]] || rp_filter_loose+="${interface} "
done
[[ -z "$rp_filter_loose" ]] || {
    echo "ERROR: reverse-path filtering is not strict (1) on: ${rp_filter_loose}" >&2
    exit 1
}

# Automatic security updates (CIS 2.1) have to match real archives. The
# origin patterns written by 10-unattended-upgrades.sh are matched on
# origin, label and codename, which apt takes straight from each archive's
# Release file. Assert that the security and backports Release files apt
# downloaded carry exactly those values. A pattern that matches nothing
# fails silently: nothing would ever be upgraded.
CODENAME=$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release | tr -d '"')
origins_found=""
for release_file in /var/lib/apt/lists/*_dists_*_InRelease /var/lib/apt/lists/*_dists_*_Release; do
    [[ -f "$release_file" ]] || continue
    origins_found+="origin=$(sed -n 's/^Origin: *//p' "$release_file" | head -n 1)"
    origins_found+=",label=$(sed -n 's/^Label: *//p' "$release_file" | head -n 1)"
    origins_found+=",codename=$(sed -n 's/^Codename: *//p' "$release_file" | head -n 1)"$'\n'
done
echo "Configured apt archives:" >&2
printf '%s' "$origins_found" >&2
for required in \
    "origin=Debian,label=Debian-Security,codename=${CODENAME}-security" \
    "origin=Debian Backports,label=Debian Backports,codename=${CODENAME}-backports"; do
    grep -qxF -- "$required" <<< "$origins_found" || {
        echo "ERROR: no configured apt archive matches ${required}, which unattended-upgrades needs" >&2
        exit 1
    }
done

# Keep the dry run's view of the allowed origins in the build log.
UA_DEBUG=$(unattended-upgrade --dry-run --debug 2>&1) || {
    echo "ERROR: unattended-upgrade --dry-run failed:" >&2
    printf '%s\n' "$UA_DEBUG" >&2
    exit 1
}
# The archive check above proves the Release files carry the right values;
# this proves unattended-upgrades loaded the matching patterns.
ALLOWED_ORIGINS=$(grep -E 'Allowed origins are' <<< "$UA_DEBUG") || {
    echo "ERROR: unattended-upgrade --dry-run did not report its allowed origins" >&2
    exit 1
}
for expected in "origin=Debian,codename=${CODENAME}-security,label=Debian-Security" \
    "origin=Debian Backports,codename=${CODENAME}-backports,label=Debian Backports"; do
    grep -qF -- "$expected" <<< "$ALLOWED_ORIGINS" || {
        echo "ERROR: unattended-upgrades did not load the origin ${expected}" >&2
        exit 1
    }
done

# Verify core services are enabled to start on next boot
systemctl is-enabled sshd
systemctl is-enabled auditd
systemctl is-enabled fail2ban

# UFW must be enabled
ufw status | grep -q "Status: active"

# The deploy user must exist (created in 01-users.sh)
id deploy &>/dev/null

# The deploy user must NOT be in the sudo group — its sudo access comes
# only from /etc/sudoers.d/deploy (added in 01-users.sh). Membership in sudo
# would silently broaden the NOPASSWD scope via /etc/sudoers %sudo.
if id -nG deploy | tr ' ' '\n' | grep -qw sudo; then
    echo "ERROR: deploy user is in the sudo group (should only have /etc/sudoers.d/deploy)" >&2
    exit 1
fi

# The snapshot must not carry the build droplet's first boot (fini-infra
# #226). 12-cloud-init-clean.sh leaves the state described here just before
# this check runs. These assertions sit last so that anything in this script
# which put the state back also fails the build.
cloud_leftovers=""
if [[ -d /var/lib/cloud ]]; then
    # Every entry, not only the first: one error message should name them all.
    cloud_leftovers=$(find /var/lib/cloud -mindepth 1 2>/dev/null)
fi
[[ -z "$cloud_leftovers" ]] || {
    echo "ERROR: /var/lib/cloud is not empty: ${cloud_leftovers//$'\n'/ } are left from the build droplet" >&2
    exit 1
}
for stale_log in /var/log/cloud-init.log /var/log/cloud-init-output.log; do
    [[ ! -e "$stale_log" ]] || {
        echo "ERROR: ${stale_log} is still in the image, so every droplet's log would start with the build droplet's first boot" >&2
        exit 1
    }
done
# systemd 237 and later replace "uninitialized" with a new machine ID on the
# next boot. Any other value would ship the build droplet's ID to every
# droplet made from the snapshot.
[[ "$(</etc/machine-id)" == "uninitialized" ]] || {
    echo "ERROR: /etc/machine-id is not 'uninitialized', so every droplet made from the snapshot would share the build droplet's machine ID" >&2
    exit 1
}
