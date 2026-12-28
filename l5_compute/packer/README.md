# l5_compute/packer — Hardened Debian 13 Image

Builds a CIS Level 1 hardened Debian 13 (Trixie) custom image for
DigitalOcean droplets using HashiCorp Packer.

## Usage

```shell
just packer-build
```

## Variables

| Name | Description | Default | Required |
| ---- | ----------- | ------- | :------: |
| `region` | DigitalOcean region for build droplet | `nyc3` | no |
| `size` | Droplet size for build | `s-1vcpu-1gb` | no |
| `base_image` | DigitalOcean image slug | `debian-13-x64` | no |
| `ssh_keypair_name` | DO-registered SSH key name | `deploy-fini` | no |
| `deploy_public_key` | Public key for deploy user's authorized_keys | - | yes |
| `trusted_admin_ips` | Admin IPs fail2ban never bans (comma- or space-separated, from 1Password); see "Trusted admin IPs" | - | no |
| `snapshot_name` | Versioned snapshot name (git tag + timestamp) | - | yes |
| `digitalocean_token` | DigitalOcean API token (from 1Password) | - | yes |

## Snapshot Naming

Snapshots are named `{git-tag}-YYYY-MM-DD-HHMM` (e.g., `v4.7-2026-12-28-0930`)
and tagged with `fini-debian13-hardened-latest`, `cis-level1`, and `debian13`
at build time. Snapshots built before the move to Debian 13 carry
`fini-debian12-hardened-latest` and `debian12` instead, so the last Debian 12
image stays findable for rollback.

> **Note:** Packer-built droplet snapshots are exposed by the DigitalOcean API
> under `/v2/snapshots`, not `/v2/images`. `doctl compute image list-user`
> (which hits `/v2/images`) will not find them — use `doctl compute snapshot
> list` instead.

## Promotion

`just packer-build` invokes `just packer-promote <snapshot-name>` after every
successful build. The promote step ensures **exactly one** snapshot — the
most recent successful build — carries the
`fini-debian13-hardened-latest` tag:

- applies `fini-debian13-hardened-latest` to the just-built snapshot
  (defensively, in case it was stripped manually), and
- removes that tag from every prior snapshot that still has it.

Prior snapshots retain `cis-level1` and the `debian12` or `debian13` tag of
their generation; only the `latest` tag moves forward. If the promote step
fails, `packer-build` exits non-zero — rerun `just packer-promote
<snapshot-name>` by hand to recover (the recipe is idempotent).

## Spinning Up a Droplet from a Snapshot

```shell
# source the DigitalOcean API token from 1Password
source bin/do-token.sh
export DIGITALOCEAN_ACCESS_TOKEN="$DIGITALOCEAN_TOKEN"

# list snapshots tagged fini-debian13-hardened-latest (returns exactly one row)
doctl compute snapshot list --format "ID,Name,Regions,Tags" --no-header \
  | grep fini-debian13-hardened-latest

# create a droplet from a snapshot (use the ID from the command above)
doctl compute droplet create <name> \
  --image <snapshot-id> \
  --region nyc3 \
  --size s-1vcpu-1gb \
  --ssh-keys deploy-fini \
  --wait
```

The `--image` flag accepts snapshot IDs as well as public image slugs. For
production deployments, pin to a specific timestamped name (e.g.,
`v4.7-2026-12-28-0930`) rather than floating to whatever currently carries
`fini-debian13-hardened-latest` — the latest tag is a human-discovery aid,
not a deployment pin. To enumerate every hardened snapshot regardless of
recency or Debian version, grep for `cis-level1|fini-debian` instead (see
`just packer-check`).

## Post-quantum SSH

The image installs OpenSSH from `trixie-backports`, pinned to the `openssh-*`
packages only (`/etc/apt/preferences.d/openssh-backports`), because two things
we want need a newer sshd than the OpenSSH 10.0 in Debian 13:

- **Post-quantum key exchange.** `03-ssh-hardening.sh` puts `mlkem768x25519-sha256`
  first in `KexAlgorithms`, so a recording of today's traffic can't be
  decrypted tomorrow with a quantum computer. OpenSSH 10 prefers that
  algorithm already; naming it keeps a later change to the defaults from
  quietly dropping it.
- **ML-DSA login keys.** An `ssh-mldsa44-ed25519` key needs OpenSSH 10.6, which
  exists only in backports. `99-sanity-check.sh` fails the build unless sshd
  accepts that key type.

Unattended upgrades keep the backported OpenSSH current:
`10-unattended-upgrades.sh` allows the `Debian Backports` origin next to the
security pocket. Backports is `NotAutomatic`, so no other package moves to
backports on its own.

Keys generated with OpenSSH 10.4 or 10.5 used an experimental ML-DSA format
(`ssh-mldsa44-ed25519@openssh.com`) that 10.6 no longer accepts. Regenerate
them with 10.6 or newer and re-register the new public key before moving a
droplet to an ML-DSA key.

## Login keys

sshd reads each user's login keys from two files:

- `.ssh/authorized_keys` holds the keys baked into the image. For `deploy`
  that is the public key in the Packer variable `deploy_public_key`.
- `.ssh/authorized_keys.d/<user>` holds the keys a droplet brings itself: its
  user data writes them there with cloud-init's `write_files`.

The second file exists because cloud-init keeps a list of key types it accepts
in `ssh_authorized_keys` and drops any other entry without an error or a
warning. `ssh-mldsa44-ed25519` is not on the list in cloud-init 25.1, the
version in Debian 13, nor on cloud-init's development branch, so user data
that hands sshd a post-quantum key that way leaves the key out and reports
success ([upstream report](https://github.com/canonical/cloud-init/issues/7303)).
`write_files` writes whatever content it is given.

```yaml
#cloud-config
write_files:
  - path: /home/deploy/.ssh/authorized_keys.d/deploy
    owner: deploy:deploy
    permissions: "0600"
    content: |
      ssh-mldsa44-ed25519 AAAA... you@example.net
```

`01-users.sh` creates `/home/deploy/.ssh/authorized_keys.d` owned by `deploy`
with mode `700`. sshd refuses keys stored in a file or directory that other
users can write to, so the entry names the owner and the mode as above.
`99-sanity-check.sh` fails the build unless sshd lists both files.

## fail2ban

`08-fail2ban.sh` gives fail2ban one jail, `sshd`, with the thresholds of the
`[DEFAULT]` section of `jail.local`: five failures within ten minutes ban
the source IP for fifteen minutes (#220). The jail used to stop at three,
which was harsh on a key-only image, where a mistyped `ssh root@...`
typically costs a single failure.

The jail reads the journal with the match Debian sets for it in
`/etc/fail2ban/jail.d/defaults-debian.conf`: entries from the `ssh.service` unit or the
`sshd` process. OpenSSH 9.8 and later have a separate `sshd-session` process handle each
connection and write its lines. Those processes log under `ssh.service`, so the jail sees
them, although the match does not name them. The `sshd` filter's own match does name
`sshd-session`, but a setting on the jail overrides the filter's. `99-sanity-check.sh` fails
the build unless the jail's match selects the journal entry of an SSH login made during the
build.

Whether a refused login counts depends on the lines sshd writes and on the
stock `sshd` filter, which the jail uses in its default mode:

- Not counted: the `Connection closed by authenticating user ... [preauth]`
  line that ends a failed login, and `Failed publickey` for a user who
  exists.
- Counted: `ROOT LOGIN REFUSED`, once for each `ssh root@...` that signs
  with a key already in root's `authorized_keys`; `maximum authentication
  attempts exceeded`, once for a connection that uses up `MaxAuthTries`;
  `Failed publickey-hostbound-v00@openssh.com for ...`, which newer OpenSSH
  clients write in place of the exempt `Failed publickey` line, once a
  connection has two failures; and `Invalid user`, once for a connection
  that names a user who doesn't exist.

Those rules belong to the stock filter and to sshd at the time of writing,
Debian 13's fail2ban 1.1.0 and OpenSSH 10.6, and an update to either can
change them. To see which lines in the journal count on a droplet now, run
`sudo fail2ban-regex systemd-journal /etc/fail2ban/filter.d/sshd.conf --print-all-matched`.

A banned address sees `Connection refused`, as if sshd had died, because the
ban action is `ufw` and it rejects traffic. `sudo fail2ban-client status sshd`
lists the banned addresses, and `sudo fail2ban-client set sshd unbanip <ip>`
lifts a ban.

## Trusted admin IPs

The hardened image makes it easy to lock yourself out, so `08-fail2ban.sh`
writes the addresses in the Packer variable `trusted_admin_ips` into
`ignoreip`, so fail2ban never counts a failure from them.

- `just packer-build` reads the list from the 1Password item
  `trusted-admin-ips-fini` (vault `Private`, field `credential`) as a
  comma-separated list. This repository is public, so the addresses are never
  committed. A missing or empty value fails the build rather than shipping an
  image without them.
- A build with an empty list writes no `ignoreip` line, and fail2ban
  behaves as it did before #213.
- The addresses are baked into the snapshot, so a changed address needs a
  rebuilt image. Setting them per droplet with cloud-init is the alternative,
  at the cost of replacing the droplet whenever `user_data` changes.

## A clean first boot

The build droplet boots once before Packer runs the scripts, and the snapshot
used to keep the evidence: a `cloud-init.log` that starts with the build
droplet's first boot, the build instance's files under `/var/lib/cloud`, and
the build droplet's machine ID on every droplet made from the image.

`12-cloud-init-clean.sh` removes them after the hardening scripts and before
the sanity check:

- `cloud-init clean` empties `/var/lib/cloud`. `--logs` also deletes the
  cloud-init logs, so a droplet's log starts with its own first boot; in
  cloud-init 25.1 the logs stay without that flag. `--seed` also removes the
  empty seed directory cloud-init creates on a first boot.
- `--machine-id` writes `uninitialized` to `/etc/machine-id`, the placeholder
  cloud images ship. systemd generates a new machine ID during the next boot,
  so each droplet has its own.

A droplet's first boot then runs like the base image's: cloud-init finds a new
instance, regenerates the host keys and runs the droplet's user data.
`99-sanity-check.sh` fails the build unless the image holds this state.

## CIS Level 1 Hardening

| Script | CIS Section | Description |
| ------ | ----------- | ----------- |
| `01-users.sh` | 5.4, 5.5 | Create `deploy` user with `NOPASSWD: ALL` sudo, SSH key-only access, and the directory for the keys a droplet's user data writes |
| `02-packages.sh` | 2.2, 2.3 | Remove unnecessary packages/services, install hardening tools, upgrade OpenSSH from trixie-backports |
| `03-ssh-hardening.sh` | 5.2 | SSH with key-only logins, strong ciphers/MACs/KEX, the post-quantum exchange first, and a second login-key file for each user |
| `04-sysctl.sh` | 3.1, 3.2, 1.1 | Kernel params, including strict reverse-path filtering on every interface; disable unused filesystems |
| `05-file-permissions.sh` | 1.1, 1.7, 4.1 | File perms, `/tmp` mount options, login banners |
| `06-pam.sh` | 5.3, 5.4 | Password quality, lockout, expiration, PAM config |
| `07-auditd.sh` | 4.1 | Audit logging rules and configuration (immutable — rule changes require reboot) |
| `08-fail2ban.sh` | 4.2 | Intrusion detection with SSH jail and trusted-IP ignore list |
| `09-ufw.sh` | 3.6 | UFW default deny with SSH allow |
| `10-unattended-upgrades.sh` | 2.1 | Automatic security patches, plus the backports origin for the pinned OpenSSH |
| `11-lockdown.sh` | 5.2.4 | Disable root SSH login; no script after it may restart sshd |
| `12-cloud-init-clean.sh` | - | Remove the build droplet's cloud-init state, logs and machine ID from the snapshot |
| `99-sanity-check.sh` | - | Verify the hardened image is functional: sshd, post-quantum SSH, the second login-key file, fail2ban, `/tmp`, the automatic-update origins, and the clean first-boot state |

## Limitations

- **Snap is unsupported.** CIS 1.1.1 disables the `squashfs` kernel module
  (`install squashfs /bin/true` in `04-sysctl.sh`). Snap packages mount squashfs
  images, so any `snap install` on a provisioned host will silently fail at
  kernel-module load. If snap-based tooling is required, use a different image
  or override `04-sysctl.sh` to keep squashfs enabled (and accept the
  associated CIS deviation).

- **Audit rules are immutable on a running instance.** `07-auditd.sh` loads
  rules terminating in `-e 2`, which locks the audit subsystem at the kernel
  level. Any operator attempting to add, remove, or modify audit rules on a
  booted host will get a silent no-op from `augenrules`/`auditctl`. Tuning
  audit rules requires editing `/etc/audit/rules.d/audit.rules` and rebooting
  the instance — there is no live-reload path. Build-time rule changes are the
  intended workflow.

- **Debian 13 has no login accounting files.** The release replaced `last`,
  `lastb` and `lastlog`, and nothing creates `/var/log/wtmp`, `/var/log/btmp`,
  `/var/log/lastlog` or `/var/run/utmp` on login any more. Audit watches on
  those paths could never fire, so `07-auditd.sh` no longer loads them and only
  watches the `pam_faillock` directory. Beyond journald, the image keeps no
  record of who logged in when. Restoring login accounting is tracked in #219.

- **OpenSSH comes from trixie-backports.** The pin prefers backports for the
  `openssh-*` packages only (see "Post-quantum SSH"). If the backport were to
  disappear, apt would fall back to the release version, which cannot log in
  with ML-DSA keys.

- **No build timeout.** `packer-build` passes `-on-error=abort` so a failed
  provisioner exits cleanly, but a hung script (e.g. a network partition
  mid-`apt-get`) will block indefinitely — Packer has no native build-timeout
  for the DigitalOcean source. If a build hangs, abort it and remove the
  orphaned build droplet by hand. Each build also registers a temporary
  `packer-<uuid>` SSH key for its droplet and deletes it again during
  cleanup, so a build killed before that cleanup leaves a key behind as well:

  ```shell
  source bin/do-token.sh
  export DIGITALOCEAN_ACCESS_TOKEN="$DIGITALOCEAN_TOKEN"
  doctl compute droplet list --format "ID,Name,Status" --no-header \
    | grep -iE 'packer-[0-9a-f]{8}-[0-9a-f]{4}'
  doctl compute droplet delete <id> --force
  doctl compute ssh-key list --format "ID,Name" --no-header \
    | grep -iE 'packer-[0-9a-f]{8}-[0-9a-f]{4}'
  doctl compute ssh-key delete <id> --force
  ```

  `just packer-check` will also surface orphaned Packer droplets and leftover
  SSH keys, left behind by a failed or aborted build, and exits non-zero when
  it finds either.

## Prerequisites

- 1Password CLI authenticated (`op signin`)
- 1Password item `trusted-admin-ips-fini` (vault `Private`) holding the trusted admin IPs
- `deploy-fini` SSH key registered in DigitalOcean (`l3_permissions/deploy-ssh-key`)
- `packer` CLI installed

## Credentials

- `DIGITALOCEAN_TOKEN` — sourced via `bin/do-token.sh` from 1Password (`op://Private/digocean-fini2/credential`)
- Deploy public key — read at build time from `op://Private/deploy-ssh-key-fini/credential`
- Trusted admin IPs — read at build time from `op://Private/trusted-admin-ips-fini/credential`
<!-- BEGIN_PACKER_DOCS -->

```console
Packer Inspect: HCL2 mode

> input-variables:

var.base_image: "debian-13-x64"
var.deploy_public_key: "<unknown>"
var.digitalocean_token: "<unknown>"
var.region: "nyc3"
var.size: "s-1vcpu-1gb"
var.snapshot_name: "<unknown>"
var.ssh_keypair_name: "deploy-fini"
var.trusted_admin_ips: ""

> local-variables:


> builds:

  > <unnamed build 0>:

    sources:

      digitalocean.debian-hardened

    provisioners:

      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell
      shell

    post-processors:

      <no post-processor>
```

<!-- END_PACKER_DOCS -->
