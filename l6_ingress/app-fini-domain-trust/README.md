# l6_ingress/app-fini-domain-trust

<https://perlclass.org/> and other sites are held in
reserve against spammers and could be used for future
projects.

## Architecture

![app platform architecture](../../architecture/diagrams/digitalocean_app_platform_static_site.png)

## Log forwarding

Static sites can't forward logs to `fini-logs-search` yet. See
[terraform-provider-digitalocean#1478][tfp-1478] and the note in `main.tf`.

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
| digitalocean | 2.109.0 |
| onepassword | 3.5.0 |
| terraform | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [digitalocean_app.trust_static_site](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs/resources/app) | resource |
| [onepassword_item.digocean_fini](https://registry.terraform.io/providers/1Password/onepassword/latest/docs/data-sources/item) | data source |
| [terraform_remote_state.logs_search](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alias\_domains | List of base alias domains for the app (both apex and www will be automatically added) | `list(string)` | n/a | yes |
| domain\_name | Custom domain for the app | `string` | n/a | yes |
| environment | Environment name (dev, staging, prod) | `string` | `"prod"` | no |
| github\_branch | GitHub branch to deploy from | `string` | `"main"` | no |
| github\_repo | GitHub repository in owner/repo format | `string` | n/a | yes |
| region | DigitalOcean region for the App Platform app | `string` | `"nyc"` | no |
| source\_dir | Directory containing the static site source | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| active\_deployment\_id | The ID of the currently active deployment |
| app\_id | The ID of the app |
| app\_urn | The URN of the app |
| custom\_domains | All custom domains configured for the app (includes primary domain and all aliases with www) |
| default\_ingress | The default URL to access the app |
| environment | Environment name |
| github\_branch | The GitHub branch being deployed |
| github\_repo | The GitHub repository used as source |
| live\_url | The live URL of the app |
| log\_destination\_cluster | OpenSearch cluster name for log forwarding |
| log\_destination\_index | OpenSearch index name for log forwarding |
<!-- END_TF_DOCS -->
