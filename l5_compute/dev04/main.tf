# main.tf

# mlds_dig_ocn_2026 is an ssh-mldsa44-ed25519 key. It needs OpenSSH 10.6 or
# newer, which the hardened image installs from trixie-backports, so a
# droplet from that image can log in with it.
data "digitalocean_ssh_key" "login" {
  name = var.ssh_key_name
}

# Pinned by exact name, not the floating fini-debian13-hardened-latest tag, so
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

  # The hardened image blocks root SSH, so the key also has to reach deploy.
  # cloud-init's ssh_authorized_keys is not the way: it drops a key type it
  # does not know without a word, and ssh-mldsa44-ed25519 is one of them
  # (#225). The image has sshd read .ssh/authorized_keys.d/deploy as well, and
  # write_files takes any content, so the key goes there.
  user_data = join("\n", ["#cloud-config", yamlencode({
    write_files = [{
      path        = "/home/deploy/.ssh/authorized_keys.d/deploy"
      owner       = "deploy:deploy"
      permissions = "0600"
      content     = "${trimspace(data.digitalocean_ssh_key.login.public_key)}\n"
    }]
  })])
}
