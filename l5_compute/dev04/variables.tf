# variables.tf

variable "hostname" {
  description = "Fully qualified domain name for the dev box"
  type        = string
  default     = "dev04.fini.net"
}

variable "region" {
  description = "DigitalOcean region (the hardened snapshot must exist there)"
  type        = string
  default     = "nyc3"
}

variable "size" {
  description = "DigitalOcean droplet size slug"
  type        = string
  default     = "s-1vcpu-2gb"
}

variable "snapshot_name" {
  description = "Exact name of the hardened Debian snapshot built by l5_compute/packer"
  type        = string
  default     = "v4.7-2026-12-27-1749"
}

variable "ssh_key_name" {
  description = "Name of the DigitalOcean-registered SSH key allowed to log in as deploy"
  type        = string
  default     = "mlds_dig_ocn_2026"
}

variable "ssh_private_key_file" {
  description = "Local private key file for the key named in ssh_key_name, as the ssh_command output runs it"
  type        = string
  default     = "~/.ssh/id_mldsa44_ed25519"
}
