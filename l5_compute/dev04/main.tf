# main.tf

# RSA rather than mlds_dig_ocn_2026: that key is ssh-mldsa44-ed25519, which
# Debian 12's OpenSSH 9.2 doesn't support. DigitalOcean would accept it, but
# sshd would refuse the login.
data "digitalocean_ssh_key" "login" {
  name = var.ssh_key_name
}

# Pinned by exact name, not the floating fini-debian12-hardened-latest tag, so
# a new Packer build never replaces this box by surprise.
data "digitalocean_droplet_snapshot" "hardened_debian" {
  name   = var.snapshot_name
  region = var.region
}

resource "digitalocean_droplet" "dev04" {
  name   = var.hostname
  region = var.region
  size   = var.size
  image  = data.digitalocean_droplet_snapshot.hardened_debian.id
  tags   = ["env:dev"]

  # Only reaches root's authorized_keys (satisfies CKV_DIO_1)
  ssh_keys = [data.digitalocean_ssh_key.login.id]

  # The hardened image blocks root SSH, so the key also has to go to deploy.
  # cloud-init leaves the existing user alone and appends to its
  # authorized_keys, so the baked-in deploy-fini key keeps working.
  user_data = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = "deploy"
      ssh_authorized_keys = [trimspace(data.digitalocean_ssh_key.login.public_key)]
    }]
  })])
}
