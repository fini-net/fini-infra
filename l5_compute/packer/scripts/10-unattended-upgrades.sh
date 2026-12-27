#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# CIS 2.1 - Configure unattended-upgrades for automatic security patches

APT_CONF="/etc/apt/apt.conf.d/50unattended-upgrades"

# Origins are matched on origin, codename and label, the way Debian's
# own Trixie configuration does. The older Allowed-Origins form
# ("Debian:trixie-security") is matched against apt's suite, and the
# security archive's suite is "stable-security" rather than the
# codename, so that form matched nothing on Debian 13. The security
# pocket stays the only automatic source of general updates, plus the
# backports origin that keeps the pinned OpenSSH current
# (02-packages.sh); backports is NotAutomatic, so only packages
# installed from it ever have a backport candidate.
cat > "$APT_CONF" <<'EOF'
Unattended-Upgrade::Origins-Pattern {
    "origin=Debian,codename=${distro_codename},label=Debian-Security";
    "origin=Debian,codename=${distro_codename}-security,label=Debian-Security";
    "origin=Debian Backports,codename=${distro_codename}-backports,label=Debian Backports";
};
Unattended-Upgrade::AutoFixInterruptedDpkg "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
EOF

chmod 644 "$APT_CONF"

# Enable automatic upgrades
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
EOF

chmod 644 /etc/apt/apt.conf.d/20auto-upgrades

systemctl enable unattended-upgrades
