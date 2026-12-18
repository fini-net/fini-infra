# terraform.tfvars

github_repo = "fini-net/www-fini-net"
source_dir  = "public"

# www.fini.net has been canonical since the TWiki days, so it stays PRIMARY.
domain_name   = "www.fini.net"
alias_domains = ["fini.net"]

# Flip to true once the site passes review on the default ingress, then
# update DNS at the current provider (see README.md).
enable_custom_domains = false
