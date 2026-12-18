# TFLint configuration, applied to every module when run with --recursive.
# See https://github.com/terraform-linters/tflint-ruleset-terraform
plugin "terraform" {
  enabled = true
  preset  = "all"
}
