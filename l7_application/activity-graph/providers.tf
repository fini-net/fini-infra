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
  }

  backend "s3" {
    endpoints = {
      s3 = "https://nyc3.digitaloceanspaces.com"
    }

    bucket = "fini-terraform-state"
    key    = "l7_application/activity-graph"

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

data "onepassword_item" "github_pat" {
  vault = "Private"
  title = "github-activity-graph-token"
  # read after digocean_fini: the v3 SDK errors (-4) on concurrent item reads
  depends_on = [data.onepassword_item.digocean_fini]
}

provider "digitalocean" {
  token = data.onepassword_item.digocean_fini.credential
}
