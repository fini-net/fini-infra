# l6_ingress/app-www-fini-net

Serves [fini-net/www-fini-net](https://github.com/fini-net/www-fini-net), the
Hugo rebuild of the old TWiki site, from DigitalOcean App Platform. It's the
same trick as [`app-fini-domain-trust`](../app-fini-domain-trust): a
`static_site` component with the `html` buildpack pointed at the `public/`
directory that gets built locally and committed to the repo. App Platform
never has to run Hugo (or fetch the Blowfish Hugo module with Go), it just
ships the HTML. Every push to `main` redeploys.

## Architecture

![app platform architecture](../../architecture/diagrams/digitalocean_app_platform_static_site.png)

## Rollout

1. Make sure the DigitalOcean GitHub app can see `fini-net/www-fini-net`.
1. `just tf-plan l6_ingress/app-www-fini-net` then
   `just tf-apply l6_ingress/app-www-fini-net`.
1. Review the site at the `default_ingress` URL
   (`just tf-output l6_ingress/app-www-fini-net default_ingress`). Fix anything
   that broke outside the GitHub Pages subpath over in `www-fini-net`.
1. When it's a go, set `enable_custom_domains = true` in `terraform.tfvars` and
   apply. That attaches `www.fini.net` as `PRIMARY` (canonical since the TWiki
   days) and `fini.net` as `ALIAS`.
1. Update DNS by hand at the current provider (the zone isn't in DigitalOcean):
   - `www.fini.net` CNAME to the `default_ingress` hostname, replacing the
     CNAME to `wakkovh.fini.net`.
   - `fini.net` can't be a CNAME at the apex, so it needs whatever App
     Platform shows for the domain in the control panel (an ALIAS/ANAME
     record if the provider supports one).

## Log forwarding

Forwarding logs to `fini-logs-search` isn't possible yet. The provider (as of
v2.113.0) only offers `log_destination` on service, worker, job and function
components, not `static_site`. DigitalOcean's Go client (godo) doesn't have the
field for static sites either, so the control panel and `doctl` probably can't
do it. That makes this look like an App Platform limit, not just a provider
gap. It's tracked in
[terraform-provider-digitalocean#1478][tfp-1478]. The `log_destination_*`
outputs are there for when that changes.

[tfp-1478]: https://github.com/digitalocean/terraform-provider-digitalocean/issues/1478

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.10 |
| digitalocean | ~> 2.0 |
| onepassword | ~> 3.0 |

## Providers

| Name | Version |
| ---- | ------- |
| digitalocean | 2.113.0 |
| onepassword | 3.5.0 |
| terraform | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [digitalocean_app.www_static_site](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs/resources/app) | resource |
| [onepassword_item.digocean_fini](https://registry.terraform.io/providers/1Password/onepassword/latest/docs/data-sources/item) | data source |
| [terraform_remote_state.logs_search](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alias\_domains | Additional domains (ALIAS) that serve the same site | `list(string)` | `[]` | no |
| domain\_name | Canonical (PRIMARY) custom domain for the app | `string` | n/a | yes |
| enable\_custom\_domains | Attach the custom domains to the app (leave false until the site is reviewed and DNS is ready to move) | `bool` | `false` | no |
| environment | Environment name (dev, staging, prod) | `string` | `"prod"` | no |
| error\_document | File in source\_dir served for not-found pages | `string` | `"404.html"` | no |
| github\_branch | GitHub branch to deploy from | `string` | `"main"` | no |
| github\_repo | GitHub repository in owner/repo format | `string` | n/a | yes |
| region | DigitalOcean region for the App Platform app | `string` | `"nyc"` | no |
| source\_dir | Directory in the repo containing the pre-built static site | `string` | `"public"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| active\_deployment\_id | The ID of the currently active deployment |
| app\_id | The ID of the app |
| app\_urn | The URN of the app |
| custom\_domains | Custom domains attached to the app (empty until enable\_custom\_domains is true) |
| default\_ingress | The default ondigitalocean.app URL, for reviewing the site before the DNS cutover |
| environment | Environment name |
| github\_branch | The GitHub branch being deployed |
| github\_repo | The GitHub repository used as source |
| live\_url | The live URL of the app |
| log\_destination\_cluster | OpenSearch cluster name for log forwarding |
| log\_destination\_index | OpenSearch index name for log forwarding |
<!-- END_TF_DOCS -->
