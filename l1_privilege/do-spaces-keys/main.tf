# main.tf

# Renaming to snake_case would move a live resource address in state, so keep the
# legacy name rather than add a moved block just to satisfy the linter.
# tflint-ignore: terraform_naming_convention
resource "digitalocean_spaces_key" "key-fini-web-content" {
  name = "rw-fini-web-content"
  grant {
    bucket     = "fini-web-content"
    permission = "readwrite"
  }
}
