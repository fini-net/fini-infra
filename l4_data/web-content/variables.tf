# web-content variables

variable "region" {
  description = "DigitalOcean region"
  type        = string
  default     = "nyc3" # only nyc region for DO Spaces
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "prod"
}
