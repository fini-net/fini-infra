# main.tf

# Renaming to snake_case would move a live resource address in state, so keep the
# legacy name rather than add a moved block just to satisfy the linters.
# kics-scan ignore-line
resource "digitalocean_spaces_key" "key-fini-web-content" { # tflint-ignore: terraform_naming_convention
  name = "rw-fini-web-content"
  grant {
    bucket     = "fini-web-content"
    permission = "readwrite"
  }
}
