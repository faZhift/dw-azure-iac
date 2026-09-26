# azure-iac-lab

A hands-on project for learning Infrastructure as Code on Azure with
**Terraform**, wired to a real CI/CD pipeline from day one instead of bolted
on at the end.

All environments (dev, test, prod) run in **West US** (`westus`). The
project started in North Central US and moved on 2026-09-25, because this
Azure for Students subscription can't create Azure SQL Database there —
see [docs/roadmap.md](docs/roadmap.md#subscription-constraints-that-shape-every-stage).
Terraform state lives in North Central US and is replicated to West US
and Canada Central, so no single region outage can take it out — see
[terraform/bootstrap/README.md](terraform/bootstrap/README.md).

---

## Why CI/CD before any infrastructure code

Most IaC tutorials write resources first and add a pipeline later, once
there's something to deploy. This project inverts that: the pipeline is
stage zero. Two reasons:

1. **The pipeline is infrastructure too.** It has its own failure modes
   (auth, agent availability, state locking) that are easier to learn in
   isolation, on a trivial config, than debugged for the first time
   alongside a real outage.
2. **Every later stage is exercised the same way from the start** —
   `fmt`/`validate` on every push, `plan` on every pull request, `apply` only
   after review — so the habit is built in, not retrofitted.

See [docs/01-cicd-setup.md](docs/01-cicd-setup.md) for the full setup, and
why it uses a self-hosted Azure DevOps agent instead of the usual
Microsoft-hosted one.

---

## Why Azure DevOps, and why a self-hosted agent

This subscription is an **Azure for Students** account inside a university
Entra ID tenant. That tenant has `allowedToCreateApps: false` — students
cannot create App Registrations or Service Principals. That single fact
rules out both of the usual CI/CD auth patterns:

- **OIDC federated credentials** — needs an App Registration to federate to.
- **Service principal + client secret** — same requirement.

The workaround: a **self-hosted Azure DevOps agent**, running on hardware we
control (to start, this PC), authenticated with a plain `az login` as our
own user. No app registration involved — it's the same kind of sign-in as
opening the Azure Portal. Terraform's `azurerm` provider then authenticates
by reusing that cached Azure CLI session.

The trade-off is explicit: pipeline runs only work while this machine is on
and the agent service is running, and the login will need refreshing
periodically. That's an acceptable cost for a personal lab; a later
upgrade path (documented, not yet built) is a small Azure VM with a
system-assigned Managed Identity as an always-on agent host — Managed
Identities are exempt from the same tenant policy because Azure creates
them implicitly rather than through app registration.

---

## Layout

| Path | Purpose |
|------|---------|
| `terraform/bootstrap/` | Config that creates the remote state storage account itself (the classic chicken-and-egg: you can't store a thing's state before the storage for state exists), plus its replicas and other one-per-subscription resources. First applied with local state, then its own state was moved into the storage it created. Changed only through pull requests - the pipeline plans and applies it first in every run. |
| `terraform/modules/` | The actual resource definitions, one module per concern: `workload` (resource group), `networking` (stage 03: VNets, subnets, NSGs), `monitoring` and `secrets` (stage 04: Log Analytics, flow logs, Key Vault), `database` (stage 05: Azure SQL). No backend, no provider block - both inherited from whichever environment calls them, which is what keeps dev/test/prod structurally identical. See [terraform/README.md](terraform/README.md). |
| `terraform/environments/{dev,test,prod}/` | Thin, near-identical wrappers around the module, one per environment, each with its own remote state file. See [terraform/README.md](terraform/README.md#the-promotion-model) for the promotion model - one branch, not one branch per environment. |
| `azure-pipelines.yml` | The pipeline: validate → bootstrap → (plan → apply) × dev, test, prod (and the Canada Central DR copy of prod), in order, with the bootstrap, prod and prod DR applies gated behind manual approval. |
| `docs/` | Setup and concept notes, in the order you need them. |

---

## Getting started

1. [docs/01-cicd-setup.md](docs/01-cicd-setup.md) — tooling, Azure DevOps org/project, the self-hosted agent, the pipeline itself.
2. [terraform/bootstrap/README.md](terraform/bootstrap/README.md) — the shared, one-per-subscription infrastructure (remote state storage and more), changed through PRs.
3. [terraform/README.md](terraform/README.md) — the environment/module layout and promotion model.
4. [docs/roadmap.md](docs/roadmap.md) — what's deployed, and what each upcoming stage (data, Disaster Recovery, compute) will add.
