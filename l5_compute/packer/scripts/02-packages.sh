#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Wait for cloud-init to finish (it runs apt-get concurrently on fresh DO images)
timeout 120 cloud-init status --wait 2>/dev/null || true

# Wait for any other apt processes to release the lock (bail after ~5 min)
APT_LOCK_MAX_ATTEMPTS=60
APT_LOCK_ATTEMPTS=0
while fuser /var/lib/apt/lists/lock >/dev/null 2>&1 || \
      fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do
    echo "Waiting for apt lock to be released..."
    sleep 5
    APT_LOCK_ATTEMPTS=$((APT_LOCK_ATTEMPTS + 1))
    if [[ "$APT_LOCK_ATTEMPTS" -ge "$APT_LOCK_MAX_ATTEMPTS" ]]; then
        echo "ERROR: apt lock not released after ~5 minutes; aborting" >&2
        exit 1
    fi
done

# CIS 2.2 - Remove unnecessary packages
UNNECESSARY_PACKAGES=(
    avahi-daemon
    cups
    isc-dhcp-server
    nfs-common
    nfs-kernel-server
    rpcbind
    telnet
    telnetd
    tftp
    tftpd
    xinetd
    rsh-client
    rsh-redone-client
    rsh-server
    rsh-redone-server
    nis
    ypbind
    ypserv
    whois
)

# apt-get remove exits 0 for packages that aren't installed, but it
# aborts (exit 100) if a named package isn't resolvable from any apt
# source — e.g. ypbind/ypserv/nis on Debian 12 and later, where NIS was
# dropped. --ignore-missing is accepted by remove but does NOT suppress
# the "Unable to locate package" error for cache-absent names, so we
# pre-filter against apt-cache and keep a single batched call (one
# dpkg-lock acquisition) for everything apt actually knows about. The
# full CIS list is retained intentionally even though some names are
# dead on current Debian — defense-in-depth if the image or sources
# change, and cheap to filter. No stderr redirect: genuine dpkg failures
# (broken state, dependency conflict, disk exhaustion) must surface and
# abort the build rather than ship a half-hardened image.
REMOVABLE=()
for pkg in "${UNNECESSARY_PACKAGES[@]}"; do
    if apt-cache show "$pkg" >/dev/null 2>&1; then
        REMOVABLE+=("$pkg")
    fi
done
if [[ ${#REMOVABLE[@]} -gt 0 ]]; then
    apt-get -y remove "${REMOVABLE[@]}"
fi

apt-get update

# OpenSSH from trixie-backports. ML-DSA login keys (ssh-mldsa44-ed25519)
# need OpenSSH 10.6 or newer and the Trixie release carries 10.0, which
# has the post-quantum key exchange but no ML-DSA. An apt pin limited
# to the openssh-* binaries makes the backport the candidate version
# for those packages only; every other package keeps its usual
# candidate, so nothing else moves to backports. Pinning by codename
# (n=) is unambiguous: the backports Release file uses the same
# <codename>-backports value for both Suite and Codename.
# 10-unattended-upgrades.sh allows the backports origin so the pinned
# packages keep receiving updates.
DISTRO_CODENAME=$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release | tr -d '"')
BACKPORTS_SUITE="${DISTRO_CODENAME}-backports"

# DigitalOcean's Debian 13 image already lists the backports suite in
# its apt sources; the stock Debian image does not. Add a source only
# when no deb line or Suites entry names it, so an image that has it
# does not end up with a duplicate entry. Commented-out lines do not
# count as configured.
if ! grep -rqsE "^[[:space:]]*(deb|Suites:).*\b${BACKPORTS_SUITE}\b" /etc/apt/sources.list.d/ /etc/apt/sources.list 2>/dev/null; then
    cat > /etc/apt/sources.list.d/backports.sources <<EOF
Types: deb
URIs: https://deb.debian.org/debian
Suites: ${BACKPORTS_SUITE}
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
    apt-get update
fi

cat > /etc/apt/preferences.d/openssh-backports <<EOF
# OpenSSH from ${BACKPORTS_SUITE} for ML-DSA login keys (fini-infra #214).
# Restricted to the openssh-* binaries on purpose; see 02-packages.sh.
# 700 sits above both the release (500) and the NotAutomatic default for
# backports (100), so the backport stays the candidate version for these
# packages even when the release gets a security update of its own.
Package: openssh-*
Pin: release n=${BACKPORTS_SUITE}
Pin-Priority: 700
EOF

# Both packages are already installed, so this is the upgrade to the backport.
apt-get -y install openssh-server openssh-client

if ! grep -q mldsa44 <<< "$(ssh -Q key)"; then
    echo "ERROR: OpenSSH from ${BACKPORTS_SUITE} does not offer ML-DSA key types" >&2
    exit 1
fi

# CIS 2.3 - Install required hardening packages
# pamtester is included so the PAM stack can be exercised at build time
# (see 06-pam.sh) — a syntax-only check would miss a broken /etc/pam.d chain.
apt-get -y install \
    auditd \
    fail2ban \
    libpam-pwquality \
    pamtester \
    ufw \
    unattended-upgrades \
    apt-listchanges

# CIS 2.2 - Disable unnecessary services
UNNECESSARY_SERVICES=(
    avahi-daemon
    cups
    nfs-common
    rpcbind
    autofs
)

for svc in "${UNNECESSARY_SERVICES[@]}"; do
    if systemctl is-enabled "$svc" &>/dev/null; then
        systemctl disable --now "$svc" 2>/dev/null || true
    fi
done

apt-get -y autoremove
apt-get clean
