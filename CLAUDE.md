# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working
with code in this repository.

## Project Overview

**fini-infra** is an Infrastructure as Code (IaC) project implementing
Lee Briggs' 7-layer infrastructure architecture using OpenTofu
(open-source Terraform fork) and DigitalOcean as the primary cloud provider.

## Architecture

The project follows a structured 7-layer approach:

- **l0_billing** - Cost management and billing setup
- **l1_privilege** - Identity and access management
- **l2_network** - VPCs, subnets, networking components
- **l3_permissions** - Fine-grained access controls
- **l4_data** - Databases, object stores, message queues (contains: tfstate,
  logs-cdn, web-content)
- **l5_compute** - Virtual machines, containers
- **l6_ingress** - Load balancers, CDNs, edge services
- **l7_application** - Application-specific resources

## Technology Stack

- **OpenTofu** (v1.0+) - Infrastructure provisioning
- **DigitalOcean** - Cloud provider (v2.0+ provider)
- **Just** - Command runner and build automation
- **Python 3.13** with **uv** - Architecture diagram generation
- **Diagrams library** - Infrastructure visualization

## Common Commands

### Build Automation (via justfile)

The justfile imports modules from `.just/` directory (`gh-process.just` for GitHub workflow automation):

**Git/GitHub Workflow:**

- `just list` - Show all available commands
- `just sync` - Checkout main branch, pull latest changes
- `just branch <name>` - Create timestamped branch (format: `$USER/YYYY-MM-DD-<name>`)
- `just pr` - Push branch, create PR (first commit message becomes title), watch checks, display Claude/Copilot review comments
- `just pr_checks` - Watch GHA checks and display AI review comments (Claude and Copilot)
- `just pr_update` - Update the "Done" section of PR description with current commits
- `just pr_verify` - Add or append to "Verify" section from stdin (with timestamp)
- `just merge` - Merge PR with squash, delete branch, return to main
- `just prweb` - View current PR in web browser
- `just release <version>` - Create GitHub release with auto-generated notes

**Terraform Operations:**

- `just tf-init <dir> [options]` - Initialize OpenTofu (loads 1Password credentials first)
- `just tf-plan <dir> [comment]` - Run tofu plan with validation; if comment provided, posts plan to PR
- `just tf-apply <dir> [approve]` - Apply changes, run fmt, regenerate docs; optionally auto-approve
- `just tf-docs <dir>` - Generate Terraform docs and inject into README (uses terraform-docs)
- `just check-tf-init <dir>` - Conditionally initialize if .terraform dir missing
- `just tf-state <dir> [subcommand]` - View or manipulate Terraform state (default: list)
- `just tf-output <dir> [args...]` - Display Terraform outputs (extra args passed to `tofu output`, e.g. `--json`, or an output name)
- `just tf-destroy <dir> [approve]` - Destroy infrastructure (with 3-second warning); optionally auto-approve
- `just tf-import <dir> <addr> <id>` - Import existing resource into Terraform state

### Infrastructure Management

- `tofu init` - Initialize OpenTofu (run in layer directories)
- `tofu plan` - Plan infrastructure changes
- `tofu apply` - Apply infrastructure changes
- `tofu fmt` - Format Terraform files

**1Password Integration**: All Terraform commands source credentials via `bin/do-creds.sh`:

- Reads Spaces credentials from vault "Private", item "allbuckets-fini-2025" via the `op` CLI
- Exports both `AWS_*` and `SPACES_*` environment variables (DigitalOcean Spaces is S3-compatible)
- Sets `OP_ACCOUNT` automatically from `op account ls`
- All `just tf-*` commands automatically source this script
- Must be authenticated to 1Password CLI (`op signin`) before running Terraform operations (needed by `do-creds.sh`)
- The onepassword provider (v3) does not use the `op` CLI - it authenticates via 1Password desktop-app integration using the `account` name set in each module's provider block (the desktop app must be running and unlocked, with "Integrate with the 1Password SDKs" enabled in Settings > Developer; an approval prompt appears in the app on first use and access expires after 10 minutes of inactivity)
- Provider configuration in `providers.tf` uses onepassword data source for DigitalOcean token

### Architecture Diagrams

- Located in `architecture/diagrams/`
- Execute with `uv run --script <diagram-name>.py`
- Uses Python with self-contained uv shebangs (`#!/usr/bin/env -S uv run --script`)
- Generates PNG files using the diagrams library

### Quality Assurance

- `just shellcheck` - Extract and lint all bash scripts from justfiles
- `markdownlint-cli2 **/*.md` - Lint markdown files
- `tofu fmt -check -recursive` - Check Terraform formatting
- `just tflint` - Lint every Terraform module (matches CI)
- `checkov` - Security scanning

## Development Workflow

1. **Branch Creation**: Use `just branch <name>` from main - creates timestamped branches
2. **PR Workflow**: `just pr` automates push, PR creation (using last commit message), watches CI checks, and displays Claude/Copilot review comments
3. **Merge**: `just merge` performs squash merge, deletes branch, returns to main
4. **1Password Authentication**: Must be signed in to 1Password CLI (`op signin`) before running Terraform commands, and the 1Password desktop app must be running/unlocked for the onepassword provider (v3)
5. Active Terraform code exists in:
   - `l1_privilege/do-spaces-keys/` - DigitalOcean Spaces access key management
   - `l4_data/tfstate/` - Remote state backend configuration
   - `l4_data/logs-cdn/` - CDN logging storage
   - `l4_data/web-content/` - Static web content storage
   - `l6_ingress/cdn-fini-domain-trust/` - CDN configuration and domain trust setup
   - `l6_ingress/app-fini-domain-trust/` - DigitalOcean App Platform domain configuration
   - `l6_ingress/app-www-fini-net/` - DigitalOcean App Platform static site for `www.fini.net` (Hugo output committed in `fini-net/www-fini-net`)
   - `l7_application/hund-status/` - Hund.io status page integration (experimental)
6. **Terraform State Backend**: Uses DigitalOcean Spaces (S3-compatible) with state locking via lockfile
7. DigitalOcean and 1Password providers are pre-configured in all layer directories

## CI/CD Pipeline

GitHub Actions workflows run on push/PR to main (most are filtered by path):

**Linting and validation:**

- **terraform-lint.yml** - `tofu fmt` check, `tofu validate` on every module (no backend
  or credentials), and recursive TFLint with the root `.tflint.hcl`
- **packer-lint.yml** - ShellCheck on provisioner scripts, `packer validate` and `packer fmt`
- **markdownlint.yml** - Markdown standards enforcement (markdownlint-cli2)
- **actionlint.yml** - GitHub Actions workflow validation
- **renovate-validate.yml** - Validates `.github/renovate.json`

**Security scanning** (SARIF results land in the GitHub Security tab):

- **checkov.yml** - Infrastructure-as-code security scanning
- **kics.yml** - Second infrastructure-as-code scanner (Checkmarx KICS, different rule set
  than Checkov); fails on high severity. Suppress false positives inline with
  `# kics-scan ignore-line` plus a comment saying why
- **semgrep.yml** - Semgrep OSS with the `p/terraform`, `r/bash`, `p/python` and
  `p/github-actions` rule packs (no account needed); fails only on ERROR severity, plus a
  weekly run. Its two INFO notes in `.just/lib/template_update.sh` belong upstream in
  `fini-net/template-repo`, since `.just/` is synced from there
- **codeql.yml** - CodeQL for `python` (diagram scripts) and `actions` (workflows), plus a
  weekly run. Advanced setup, so CodeQL "default setup" must stay off in repo settings
- **gitleaks.yml** - Secret scanning across commits
- **trufflehog.yml** - Second secret scanner that checks whether found secrets still work;
  fails only on verified or uncheckable secrets. Push/PR runs scan their commits; the weekly
  and manual runs scan full history
- **dependency-review.yml** - PR-only check that fails on dependency changes adding
  high-severity vulnerabilities (mostly Renovate's action bumps here)
- **zizmor.yml** - GitHub Actions workflow security analysis
- **scorecards.yml** - OpenSSF Scorecard supply-chain checks (push to main, weekly, branch
  protection changes)

**Automation:**

- **claude.yml** - Claude Code integration
- **claude-code-review.yml** - Automated AI code reviews (comments visible via `just pr_checks`)
- **auto-assign.yml** - Auto-assign PRs to repository owner
- **release.yml** - Publishes a GitHub release when a `v*` tag is pushed

Repo-level GitHub settings also cover secret scanning with push protection, and
Dependabot alerts (alerts only; Renovate opens all update PRs).

## Configuration

- **1Password CLI** - Required by `bin/do-creds.sh` for Spaces credentials (item "allbuckets-fini-2025" in "Private" vault) at runtime
- **1Password desktop app** - Required by the onepassword provider (v3): running and unlocked, with "Integrate with the 1Password SDKs" enabled (Settings > Developer). Reads the DigitalOcean API token (item "digocean-fini2" in "Private" vault) via the `account` name in each module's provider block. For headless automation, provider v3 also supports service accounts (`OP_SERVICE_ACCOUNT_TOKEN`), but they cannot read built-in Private vaults - the secrets would need to move to a dedicated vault first
- **Python dependencies** - Managed by uv with inline script metadata (PEP 723) in diagram files
- **GitHub CLI** - Required for automated PR workflows (`gh` command)
- **terraform-docs** - Used by `just tf-docs` to inject documentation into README files

## Key Architecture Decisions

- **State Management**: Remote state in DigitalOcean Spaces bucket `fini-terraform-state` using S3-compatible backend with lockfile-based state locking (configured in `providers.tf` backend block)
- **Credential Management**: All secrets retrieved dynamically from 1Password at runtime - never stored in code or version control
- **Layer Structure**: Following Lee Briggs' 7-layer IaC architecture for clear separation of concerns and dependency management
- **Provider Configuration**: Standard `providers.tf` pattern in each module with onepassword data source fetching DigitalOcean token
- **Automation**: Extensive use of `just` for workflow automation, standardization, and GitOps integration
- **PR Workflow**: First commit message becomes PR title; PR body auto-generated from commit list; AI reviews from Claude and Copilot displayed after checks complete
