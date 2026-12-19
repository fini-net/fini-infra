# variables.tf

variable "region" {
  description = "DigitalOcean region for the App Platform app"
  type        = string
  default     = "nyc"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "prod"
}

variable "github_repo" {
  description = "GitHub repository in owner/repo format"
  type        = string
}

variable "github_branch" {
  description = "GitHub branch to deploy from"
  type        = string
  default     = "main"
}

variable "source_dir" {
  description = "Directory in the repo containing the pre-built static site"
  type        = string
  default     = "public"
}

variable "error_document" {
  description = "File in source_dir served for not-found pages"
  type        = string
  default     = "404.html"
}

variable "enable_custom_domains" {
  description = "Attach the custom domains to the app (leave false until the site is reviewed and DNS is ready to move)"
  type        = bool
  default     = false
}

variable "domain_name" {
  description = "Canonical (PRIMARY) custom domain for the app"
  type        = string
}

variable "alias_domains" {
  description = "Additional domains (ALIAS) that serve the same site"
  type        = list(string)
  default     = []
}
