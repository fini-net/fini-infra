# Overmind Evaluation

Evaluated for [issue #82](https://github.com/fini-net/fini-infra/issues/82) in
December 2026. **Verdict: deferred.** It looks like a neat tool, but it can't see
our infrastructure yet.

## What Overmind Is

[Overmind](https://overmind.tech/) takes a Terraform/OpenTofu plan, maps each
planned change onto the live resources it touches, and then walks the
dependency graph out from there. You get a "blast radius" view and a risk
summary posted on the PR. The idea is that a reviewer doesn't need years of
tribal knowledge to spot that changing bucket X breaks CDN Y. That's handy
in a repo split into seven layers, where the dependencies run between
directories.

## What We Found

### No DigitalOcean support

This is the dealbreaker. Overmind's discovery sources live in its open source
CLI repo, and the
[sources directory](https://github.com/overmindtech/cli/tree/main/docs.overmind.tech/docs/sources)
has exactly four entries: `aws`, `gcp`, `k8s`, and `stdlib`. A code search for
`digitalocean` across
[overmindtech/cli](https://github.com/overmindtech/cli) comes up empty.

Nearly everything we manage is a DigitalOcean resource (Spaces buckets, CDN
endpoints, App Platform apps, Spaces keys). None of those would map onto
anything Overmind knows about. The `stdlib` sources (DNS, HTTP, certificates,
IP) might pick up a stray hostname, but that's a long way from a real blast
radius. We'd mostly be paying in setup time to get a PR comment that says
"we didn't recognize any of this."

### Our plans don't run in CI

Overmind's GitHub integration is the
[overmindtech/actions](https://github.com/overmindtech/actions) pair
`install-cli` + `submit-plan`. `submit-plan` takes an `ovm-api-key` and the
`tofu show -json` output for the plan. It still needs someone to *produce* a
plan in CI, and ours can't. Every `just tf-*` recipe gets credentials from
1Password: `bin/do-creds.sh` uses the `op` CLI, and the onepassword provider
uses desktop-app integration. Neither works on a GitHub runner. Fixing that
would mean either DO/Spaces secrets in GitHub Actions, or a 1Password service
account with the secrets moved out of the Private vault. That's a real
security tradeoff. I'm not going to make it for a tool that can't read our
resources anyway.

### The parts that would have been easy

- **Pricing:** the [free tier](https://overmind.tech/pricing) is unlimited use
  for one repository, which is exactly our size.
- **OpenTofu:** the `overmind terraform plan` wrapper passes args through to
  the underlying binary. Their Docker image (`ghcr.io/overmindtech/cli`) ships
  OpenTofu.
- **Local submission:** `overmind changes submit-plan --ticket-link <PR url>
  tfplan.json` uploads a plan generated on a laptop and links it to the PR.
  So the CI credential problem has a workaround.

## If We Revisit

The low-friction path would be a `just tf-overmind <dir>` recipe that copies the
`tf-plan` comment flow in the [justfile](../justfile):

1. `tofu plan -out=just.tfplan`
2. `tofu show -json just.tfplan > tfplan.json`
3. `overmind changes submit-plan --ticket-link "$(gh pr view --json url -q .url)" tfplan.json`

Credentials stay in 1Password on the laptop, no secrets go to GitHub, and the
Overmind GitHub App posts the analysis on the PR.

Revisit when either of these happens:

- Overmind adds a DigitalOcean source (watch the sources directory above), or
- we start managing AWS, GCP, or Kubernetes resources in this repo.
