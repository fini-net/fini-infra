# FINI Infra Architecture Diagrams

## Requirements

To rebuild these architecture diagrams you will need:

- The [diagrams](https://diagrams.mingrammer.com/) library, which has
  [good documentation](https://diagrams.mingrammer.com/docs/guides/diagram).
- [uv](https://github.com/astral-sh/uv) package manager installed

`uv` is like magic - you don't have to care whether the virtualenv
exists or not - it will just create it for you on the fly.
Even more amazing is how it can do all of that in a fraction
of a second for the not tiny `diagrams` module AND all of its
dependancies.  Inconceivable!

## Static Web Serving

Retired design, kept for reference. This was the DigitalOcean CDN plus
Spaces setup for `www.bettywalls.com`, and it fought me every step of the
way. App Platform ([`app-fini-domain-trust`](../../l6_ingress/app-fini-domain-trust))
won that fight easily, so the module was removed. If you want to try the
CDN route anyway, the
[last version of the code](https://github.com/fini-net/fini-infra/tree/e75b58bc9d06325d371494326e78199bc0b3b318/l6_ingress/cdn-fini-domain-trust)
still lives in git history.

![diagram for static web serving](fini_static_web_serving.png)

## Authelia SSO

![diagram for Authelia SSO](authelia_sso_infrastructure.png)
