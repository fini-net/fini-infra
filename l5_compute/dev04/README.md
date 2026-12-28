# l5_compute/dev04

Terraform configuration for the `dev04.fini.net` dev box: a 2 GB droplet built from our
[hardened Debian 13 image](../packer/README.md).

## Usage

```bash
just tf-plan l5_compute/dev04
just tf-apply l5_compute/dev04
```

## Logging in

Log in as `deploy`, which has passwordless sudo. The hardened image blocks root SSH.

```bash
just tf-output l5_compute/dev04 ssh_command
```

The command names the private key file in `ssh_private_key_file`, the local half of the
DigitalOcean key `ssh_key_name`.

## How the login key reaches deploy

DigitalOcean's `ssh_keys` setting only populates root's `authorized_keys`, so the user data
has to deliver the key to `deploy` as well. It writes the key to
`/home/deploy/.ssh/authorized_keys.d/deploy` with cloud-init's `write_files`. The image has
sshd read that file next to `authorized_keys`, which keeps the key baked into the image.

The key is `mlds_dig_ocn_2026`, an `ssh-mldsa44-ed25519` key that needs the OpenSSH 10.6 the
image installs from backports. It cannot go through cloud-init's `ssh_authorized_keys`:
cloud-init drops a key type it does not know without an error, and this is one of them
([upstream report](https://github.com/canonical/cloud-init/issues/7303)). The image's README
has the details.

## Things that will bite you

- **Changing the image, key, region or `user_data` replaces the droplet**, along with anything
  stored on it. Read the plan before applying.
- **Only SSH is open.** The image's UFW rules deny all other inbound traffic, so open ports on
  the box as you need them.
- **DNS lives elsewhere.** The `dev04` record belongs in the `fini-domains` repo and needs
  updating if the droplet is replaced.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.10 |
| digitalocean | ~> 2.0 |
| onepassword | ~> 3.0 |

## Providers

| Name | Version |
| ---- | ------- |
| digitalocean | 2.113.0 |
| onepassword | 3.5.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [digitalocean_droplet.dev04](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs/resources/droplet) | resource |
| [digitalocean_droplet_snapshot.hardened_debian](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs/data-sources/droplet_snapshot) | data source |
| [digitalocean_ssh_key.login](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs/data-sources/ssh_key) | data source |
| [onepassword_item.digocean_fini](https://registry.terraform.io/providers/1Password/onepassword/latest/docs/data-sources/item) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| hostname | Fully qualified domain name for the dev box | `string` | `"dev04.fini.net"` | no |
| region | DigitalOcean region (the hardened snapshot must exist there) | `string` | `"nyc3"` | no |
| size | DigitalOcean droplet size slug | `string` | `"s-1vcpu-2gb"` | no |
| snapshot\_name | Exact name of the hardened Debian snapshot built by l5\_compute/packer | `string` | `"v4.7-2026-12-27-1749"` | no |
| ssh\_key\_name | Name of the DigitalOcean-registered SSH key allowed to log in as deploy | `string` | `"mlds_dig_ocn_2026"` | no |
| ssh\_private\_key\_file | Local private key file for the key named in ssh\_key\_name, as the ssh\_command output runs it | `string` | `"~/.ssh/id_mldsa44_ed25519"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| droplet\_id | The ID of the dev droplet |
| droplet\_urn | The URN of the dev droplet |
| image | The snapshot ID the dev droplet was built from |
| ipv4\_address | The public IPv4 address of the dev droplet |
| ipv4\_address\_private | The private IPv4 address of the dev droplet |
| name | The name of the dev droplet |
| region | The region where the dev droplet is deployed |
| size | The size/plan of the dev droplet |
| ssh\_command | Command to log in to the dev droplet |
<!-- END_TF_DOCS -->
