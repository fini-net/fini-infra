#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Remove the build droplet's first boot from the snapshot (fini-infra #226).
# Runs after the hardening scripts and before the sanity check, which checks
# the state this script leaves behind.

# cloud-init clean empties /var/lib/cloud, the build instance's user data,
# scripts and status. --logs also deletes the cloud-init logs, which would
# otherwise start with the build droplet's first boot on every droplet made
# from the snapshot. --seed also removes the seed directory, which cloud-init
# creates empty on a first boot and nothing fills on DigitalOcean.
#
# --machine-id writes the word "uninitialized" to /etc/machine-id, which is
# how DigitalOcean's base image ships it. systemd generates a new machine ID
# during the next boot, so each droplet gets its own. Without it every droplet
# made from the snapshot would carry the build droplet's.
#
# A droplet's first boot is then a first boot: cloud-init sees a new instance,
# regenerates the host keys and runs the droplet's own user data.
cloud-init clean --logs --seed --machine-id
