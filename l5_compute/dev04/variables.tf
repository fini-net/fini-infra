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
  default     = "v4.2-2026-06-29-1511"
}

variable "ssh_key_name" {
  description = "Name of the DigitalOcean-registered SSH key allowed to log in as deploy"
  type        = string
  default     = "rsa_dig_ocn_2018"
}
