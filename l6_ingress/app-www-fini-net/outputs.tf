# outputs.tf

output "app_id" {
  description = "The ID of the app"
  value       = digitalocean_app.www_static_site.id
}

output "app_urn" {
  description = "The URN of the app"
  value       = digitalocean_app.www_static_site.urn
}

output "default_ingress" {
  description = "The default ondigitalocean.app URL, for reviewing the site before the DNS cutover"
  value       = digitalocean_app.www_static_site.default_ingress
}

output "live_url" {
  description = "The live URL of the app"
  value       = digitalocean_app.www_static_site.live_url
}

output "active_deployment_id" {
  description = "The ID of the currently active deployment"
  value       = digitalocean_app.www_static_site.active_deployment_id
}

output "custom_domains" {
  description = "Custom domains attached to the app (empty until enable_custom_domains is true)"
  value       = [for d in local.custom_domains : d.name]
}

output "github_repo" {
  description = "The GitHub repository used as source"
  value       = var.github_repo
}

output "github_branch" {
  description = "The GitHub branch being deployed"
  value       = var.github_branch
}

output "log_destination_cluster" {
  description = "OpenSearch cluster name for log forwarding"
  value       = data.terraform_remote_state.logs_search.outputs.cluster_id
}

output "log_destination_index" {
  description = "OpenSearch index name for log forwarding"
  value       = data.terraform_remote_state.logs_search.outputs.app_platform_index
}

output "environment" {
  description = "Environment name"
  value       = var.environment
}
