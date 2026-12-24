# providers.tf

terraform {
  required_version = ">= 1.10"

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.0"
    }
    onepassword = {
      source  = "1Password/onepassword"
      version = "~> 3.0"
    }
    opensearch = {
      source  = "opensearch-project/opensearch"
      version = "~> 2.0"
    }
  }

  backend "s3" {
    endpoints = {
      s3 = "https://nyc3.digitaloceanspaces.com"
    }

    bucket = "fini-terraform-state"
    key    = "l4_data/fini-logs-search"

    # Deactivate a few AWS-specific checks
    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_s3_checksum            = true
    region                      = "us-east-1"

    # Enable state locking with a lockfile
    use_lockfile = true
  }
}

# onepassword v3 dropped op_cli_path: authentication uses 1Password desktop-app
# integration with the account named below (approval prompt appears in the
# 1Password app). The op CLI in bin/do-creds.sh still authenticates via the
# OP_ACCOUNT env var (account UUID) exported by bin/op-account.sh.
provider "onepassword" {
  account = "Our Family"
}

data "onepassword_item" "digocean_fini" {
  vault = "Private"
  title = "digocean-fini2"
}

provider "digitalocean" {
  token = data.onepassword_item.digocean_fini.credential
}

# OpenSearch provider for managing indices, ISM policies, and index templates
# Note: This provider connects to the OpenSearch cluster after it's created.
# While the cluster is parked there are no opensearch resources, so the
# placeholder URL is never contacted.
provider "opensearch" {
  url               = local.logs_search != null ? "https://${local.logs_search.host}:${local.logs_search.port}" : "https://opensearch.disabled.invalid"
  username          = try(local.logs_search.user, null)
  password          = try(local.logs_search.password, null)
  sign_aws_requests = false
  insecure          = false

  # The cluster must exist before this provider can connect
  # This creates a dependency on the database cluster resource
}
