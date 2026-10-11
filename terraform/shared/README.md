# terraform/shared — one-per-subscription infrastructure, split by region

Everything here exists once for the whole subscription, not once per
environment. It used to be a single folder, `terraform/bootstrap`. On
2026-09-27 it was split into four **roots** (folders, each with its own
state file) so that **any single region being down never blocks changes
anywhere else**. A root that holds resources in a region can't be
planned while that region is down, because Terraform has to read every
resource in the root. A fifth root, `sqlalias/`, came with stage 06b (prod's database
DNS alias).

| Root | State key | Holds | Regions it touches |
|---|---|---|---|
| [`state/`](state/README.md) | `bootstrap.tfstate` (the name from its bootstrap days) | Terraform state storage: primary account, two replicas, object replication, data-plane roles, their audit settings | **All three** (North Central US, West US, Canada Central): replication is cross-region by nature |
| [`subscription/`](subscription/README.md) | `shared-subscription.tfstate` | Cost budget, the subscription Activity Log setting | None; subscription-wide |
| [`identity/`](identity/README.md) | `shared-identity.tfstate` | **Tier 0** (stage 08b): the pipeline identities' permissions - the custom deployer and lock roles, data roles; the owner's data roles; the SQL admin group. Runs only on the owner's PC agent, as the owner | None; subscription-wide |
| [`cicd-wus/`](cicd-wus/README.md) | `shared-cicd-wus.tfstate` | **Tier 0** (stage 08d): West US's pipeline runners - pool `mdp-iaclab-cicd-wus` and identity `id-iaclab-pipeline-wus` (module [`agent-pool`](../modules/agent-pool/README.md)). PC agent only, as the owner | West US only |
| [`cicd-cnc/`](cicd-cnc/README.md) | `shared-cicd-cnc.tfstate` | **Tier 0** (stage 08d): Canada Central's pipeline runners - pool, identity, and the Dev Center and project both pools use | Canada Central only |
| [`wus/`](wus/README.md) | `shared-wus.tfstate` | `NetworkWatcher_westus`, the platform log workspace `log-iaclab-platform-wus`, the West US copy of the compliance evidence store (`stiaclabevidencewus`, module [`evidence`](../modules/evidence/README.md)) | West US only |
| [`cnc/`](cnc/README.md) | `shared-cnc.tfstate` | `NetworkWatcher_canadacentral`, the Canada Central copy of the compliance evidence store (`stiaclabevidencecnc`) | Canada Central only |
| [`sqlalias/`](sqlalias/README.md) | `shared-sqlalias.tfstate` | Prod's fixed database address, the DNS alias `sqlalias-iaclab-prod`, and which server it points at (added in stage 06b) | None at plan time: `azapi` actions, never read back |

## How the pipeline uses them

Each root is its own **Plan / Apply** pair in `azure-pipelines.yml`, and
belongs to a chain:

- **West US chain:** `shared/wus` → dev → test → prod.
- **Canada Central chain:** `shared/cnc` → prod-dr.
- **SQL alias chain:** `shared/sqlalias` on its own; nothing waits for
  it. Also part of **DR only** runs, because a failover moves the alias.
- **`shared/state`**, **`shared/subscription`**, and tier 0 -
  **`shared/identity`**, **`shared/cicd-wus`**, **`shared/cicd-cnc`**: on
  their own; nothing waits for them. The tier-0 chains run only on the
  owner's PC agent (stage 08d).

The **Detect Changes** stage only runs the chains a change touches. The
Apply stages only run (and only ask for approval) when their plan has
changes.

## Changing any of them

Like everything in this project: **only through a pull request**. The
PR's dry run plans the roots it touches; merging applies them after
approval. Never `terraform apply` from a PC. A local **plan** is fine
for checking (read-only):

```powershell
cd terraform/shared/wus
terraform init -reconfigure `
  -backend-config="resource_group_name=rg-iaclab-tfstate-wus" `
  -backend-config="storage_account_name=stiaclabtfstatewus" `
  -backend-config="container_name=tfstate-wus" `
  -backend-config="key=shared-wus.tfstate"
terraform plan -lock=false
```

Each root's state is in its chain's home (see
[state/README.md](state/README.md), "State follows its failure domain"):

| Root | Resource group / account / container | Key |
|---|---|---|
| `wus/`, `cicd-wus/` | `rg-iaclab-tfstate-wus` / `stiaclabtfstatewus` / `tfstate-wus` | `shared-wus.tfstate`, `shared-cicd-wus.tfstate` |
| `cnc/`, `cicd-cnc/` | `rg-iaclab-tfstate-cnc` / `stiaclabtfstatecnc` / `tfstate-cnc` | `shared-cnc.tfstate`, `shared-cicd-cnc.tfstate` |
| `state/`, `subscription/`, `sqlalias/` | `rg-iaclab-tfstate` / `stiaclabtfstated4zp8b` / `tfstate` | `bootstrap.tfstate`, `shared-subscription.tfstate`, `shared-sqlalias.tfstate` |

## Referencing each other without depending on each other

`state/` and `subscription/` send logs to the platform workspace in
`wus/`. They refer to it by its **resource ID written out as a string**,
not a data source, so planning them never reads West US. A data source
would make an unrelated region's outage fail their plans.

## The one root that can't escape its regions

`state/` holds the replication **between** North Central US, West US and
Canada Central. So it can only be planned while all three are
reachable. It rarely changes and nothing waits on it: every chain keeps
its state in its own region, so a North Central US outage only pauses
`state/`, `subscription/` and `sqlalias/`. During an outage, leave it
alone; see [docs/02-break-glass.md](../../docs/02-break-glass.md).
