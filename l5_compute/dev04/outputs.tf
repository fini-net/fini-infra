# outputs.tf

output "droplet_id" {
  description = "The ID of the dev droplet"
  value       = digitalocean_droplet.dev04.id
}

output "droplet_urn" {
  description = "The URN of the dev droplet"
  value       = digitalocean_droplet.dev04.urn
}

output "name" {
  description = "The name of the dev droplet"
  value       = digitalocean_droplet.dev04.name
}

output "ipv4_address" {
  description = "The public IPv4 address of the dev droplet"
  value       = digitalocean_droplet.dev04.ipv4_address
}

output "ipv4_address_private" {
  description = "The private IPv4 address of the dev droplet"
  value       = digitalocean_droplet.dev04.ipv4_address_private
}

output "region" {
  description = "The region where the dev droplet is deployed"
  value       = digitalocean_droplet.dev04.region
}

output "size" {
  description = "The size/plan of the dev droplet"
  value       = digitalocean_droplet.dev04.size
}

output "image" {
  description = "The snapshot ID the dev droplet was built from"
  value       = digitalocean_droplet.dev04.image
}

output "ssh_command" {
  description = "Command to log in to the dev droplet"
  value       = "ssh -o IdentitiesOnly=yes -i ~/.ssh/${var.ssh_key_name}.pem deploy@${digitalocean_droplet.dev04.ipv4_address}"
}
