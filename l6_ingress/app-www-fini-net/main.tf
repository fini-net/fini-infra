# main.tf

# Remote state data source for fini-logs-search OpenSearch cluster
data "terraform_remote_state" "logs_search" {
  backend = "s3"

  config = {
    endpoints = {
      s3 = "https://nyc3.digitaloceanspaces.com"
    }

    bucket = "fini-terraform-state"
    key    = "l4_data/fini-logs-search"

    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_s3_checksum            = true
    region                      = "us-east-1"

    use_lockfile = true
  }
}

locals {
  app_name = "www-fini-net"

  # Custom domains stay off until the site has been reviewed on the default
  # ondigitalocean.app ingress and DNS is ready to move off the old host.
  custom_domains = var.enable_custom_domains ? concat(
    [{ name = var.domain_name, type = "PRIMARY" }],
    [for d in var.alias_domains : { name = d, type = "ALIAS" }],
  ) : []
}

# DigitalOcean App Platform app serving the Hugo-built www.fini.net site.
# The HTML is built locally and committed to public/ in the source repo, so
# App Platform just serves it with the html buildpack (no Hugo or Go needed).
resource "digitalocean_app" "www_static_site" {
  spec {
    name   = local.app_name
    region = var.region

    dynamic "domain" {
      for_each = local.custom_domains
      content {
        name = domain.value.name
        type = domain.value.type
      }
    }

    static_site {
      name = "www-public"

      github {
        repo           = var.github_repo
        branch         = var.github_branch
        deploy_on_push = true
      }

      source_dir       = var.source_dir
      environment_slug = "html"
      error_document   = var.error_document

      # Log forwarding to the fini-logs-search OpenSearch cluster
      # NOTE: not possible for static sites today. As of provider v2.113.0,
      # log_destination only exists on service, worker, job and function
      # components, and godo's AppStaticSiteSpec has no LogDestinations field
      # either, so this looks like an App Platform limit, not just a provider
      # gap. Tracked in:
      # https://github.com/digitalocean/terraform-provider-digitalocean/issues/1478
      # If static sites ever get support, the block would look like this:
      #
      # log_destination {
      #   name = "fini-logs-search"
      #   open_search {
      #     cluster_name = data.terraform_remote_state.logs_search.outputs.cluster_id
      #     index_name   = data.terraform_remote_state.logs_search.outputs.app_platform_index
      #     basic_auth {
      #       user     = data.terraform_remote_state.logs_search.outputs.ingest_user
      #       password = data.terraform_remote_state.logs_search.outputs.ingest_user_password
      #     }
      #   }
      # }
    }
  }
}
