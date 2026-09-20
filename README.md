# azure-iac-lab

A progressive, hands-on project for learning Infrastructure as Code on Azure —
**Bicep first, then Terraform**, building the same environment twice so the
differences between the two models become obvious rather than abstract.

Everything here is written and validated **offline**. No Azure subscription is
needed until the deploy stages, which are clearly marked.

---

## The scenario

We build one realistic environment, in stages: the infrastructure behind a small
internal web application — storage, a network, a secrets store, an app host, and
observability — then wire it to CI/CD across dev/test/prod.

Each stage is a self-contained folder plus a `README.md` explaining **why**, not
just what. Each stage is also one commit, so `git log` becomes the lesson index.

---

## Roadmap

### Track 1 — Bicep

| Stage | Folder | Concepts |
|-------|--------|----------|
| 00 | `bicep/stage-00-first-template/` | Resource declarations, API versions, `bicep build`, ARM JSON underneath |
| 01 | `bicep/stage-01-parameters/` | `param`/`var`/`output`, decorators, `.bicepparam`, `uniqueString()` |
| 02 | `bicep/stage-02-scopes/` | `targetScope`, subscription-level deploys, creating the resource group itself |
| 03 | `bicep/stage-03-modules/` | Decomposition, module inputs/outputs, dependency graph |
| 04 | `bicep/stage-04-networking/` | VNet, subnets, NSGs, service endpoints, loops (`for`) |
| 05 | `bicep/stage-05-identity/` | Managed identity, Key Vault, RBAC role assignments, `existing` |
| 06 | `bicep/stage-06-app/` | App Service plan + app, Log Analytics, App Insights, diagnostic settings |
| 07 | `bicep/stage-07-environments/` | dev/test/prod via parameter files, conditions, SKU tiering |
| 08 | `bicep/stage-08-cicd/` | GitHub Actions, `what-if`, OIDC federated credentials (no secrets) |

### Track 2 — Terraform

Rebuild stages 02–07 in `terraform/`, which adds the concepts Bicep hides:
state files, providers and versions, `plan` vs `apply`, `import`, and remote
state in an Azure Storage backend.

---

## Getting started

Tooling install and first build: see [docs/00-setup.md](docs/00-setup.md).

Then start at [bicep/stage-00-first-template/](bicep/stage-00-first-template/).

---

## Offline vs. online

| Command | Needs internet | Needs an Azure account |
|---------|----------------|------------------------|
| `bicep build` / `bicep lint` | no | no |
| `bicep format` | no | no |
| `terraform fmt` / `validate` | no | no |
| `terraform init` | yes (downloads provider once) | no |
| `az deployment ... what-if` | yes | yes |
| `terraform plan` / `apply` | yes | yes |

Stages 00–07 can be written and validated entirely offline. Stage 08 and any
actual deployment need a subscription.
