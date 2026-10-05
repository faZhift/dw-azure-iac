# Terraform

| Folder | Run by | State | Purpose |
|--------|--------|-------|---------|
| `shared/state/`, `shared/subscription/`, `shared/wus/`, `shared/cnc/`, `shared/sqlalias/` | the CI/CD pipeline, each as its own Plan/Apply pair | remote, one state file each (`bootstrap.tfstate`, `shared-subscription.tfstate`, `shared-wus.tfstate`, `shared-cnc.tfstate`, `shared-sqlalias.tfstate`) | One-per-subscription infrastructure, **split by region** so one region's outage never blocks changes elsewhere: state storage and its replicas, the budget and Activity Log, each region's Network Watcher, the platform workspace, prod's DNS alias. See [shared/README.md](shared/README.md). |
| `modules/*` | nobody directly | none | The actual resource definitions. No backend and no provider block - both are inherited from whichever environment calls them. This is what makes dev/test/prod structurally identical instead of three hand-maintained copies. Each module has its own README with the design reasoning. |
| `environments/dev/`, `environments/test/`, `environments/prod/` | the CI/CD pipeline, or you locally while iterating | remote, one state file per environment, same storage account | Thin wrappers: each calls every module with its own values (`environment`, address ranges, retention). All three live in West US (`location` / `location_short` locals at the top of each `main.tf`). |
| `environments/prod-dr/` | the CI/CD pipeline | remote, `prod-dr.tfstate` | The pre-staged Disaster Recovery (DR) copy of prod in **Canada Central** (stage 06): same modules, environment `prod`, so names end in `-prod-cnc`. Everything that costs nothing while idle - network, NSGs, workspace, flow logs, Key Vault, SQL server - but **no database** until one is restored there. Self-contained: references nothing in West US. |

### Modules (in dependency order)

| Module | Stage | Creates, per environment |
|---|---|---|
| [`workload`](modules/workload/) | 00–02 | Resource group `rg-iaclab-<env>-wus`. |
| [`networking`](modules/networking/README.md) | 03 | DMZ (Demilitarized Zone) and internal VNets (Virtual Networks), 3 subnets, peering, 3 NSGs (Network Security Groups). |
| [`monitoring`](modules/monitoring/README.md) | 04 | Log Analytics workspace, NSG rule logs, VNet flow logs + Traffic Analytics, flow-log storage account. |
| [`secrets`](modules/secrets/README.md) | 04 | Key Vault `kv-iaclab-<env>-wus`, your "Key Vault Secrets Officer" role on it, its audit log. |
| [`database`](modules/database/README.md) | 05 | Azure SQL server `sql-iaclab-<env>-wus` and database `sqldb-iaclab-<env>` (free offer in dev/test, Basic in prod), SQL firewall rules, `sql-connection-string` in the Key Vault, auditing. |

Stage 04 also depends on one thing **no module owns**: the region's
Network Watcher (`NetworkWatcher_westus` in `rg-iaclab-networkwatcher-wus`),
shared by dev/test/prod and created by [`shared/wus`](shared/wus/README.md).
See the monitoring README.

## The promotion model

One branch (`main`) is the single source of truth - there are no
`dev`/`test`/`prod` git branches. Environments are folders and separate
state files, not separate histories. Why this matters: it guarantees the
exact commit that got planned and applied to `test` is what reaches
`prod`, never a re-merged or re-planned copy that could have quietly
drifted.

```
PR opened  → Validate + Detect Changes + the FIRST plan of each chain the PR touches
             (dry run, nothing applied)
PR merged  → Validate → Detect Changes, then only the chains the change touches:
               Shared state          Plan → Apply (approval)
               Shared subscription   Plan → Apply (approval)
               West US               Shared West US → Dev → Test → Prod (approval)
               Canada Central        Shared Canada Central → Prod DR (approval;
                                     waits for Test when West US also ran)
             Every Apply runs only when its plan has changes.

DR-only run (manual, `drOnly` ticked - a West US outage):
             → Validate → Detect Changes → Shared Canada Central → Prod DR
```

`main` only accepts changes through pull requests (PRs) — a required
build-validation branch policy blocks direct pushes, and is what runs
the PR dry run. See [docs/01-cicd-setup.md](../docs/01-cicd-setup.md)
Step 9 and "Making changes, day to day."

Every `Apply` is preceded by its own `Plan` immediately before it in the
same run - see [azure-pipelines.yml](../azure-pipelines.yml). `dev` and
`test` apply automatically; `prod` pauses for a human to click approve
(configured as a check on the `production` Environment in Azure DevOps,
not in the YAML itself - see [docs/01-cicd-setup.md](../docs/01-cicd-setup.md)).

## Working on an environment locally

Same backend the pipeline uses for that environment - initialize it the
same way, with its chain's state home and that environment's own state key
(dev, test, prod: West US home below; prod-dr: `rg-iaclab-tfstate-cnc` /
`stiaclabtfstatecnc` / `tfstate-cnc` - see
[shared/README.md](shared/README.md), "Changing any of them"):

```powershell
cd terraform/environments/dev
terraform init `
  -backend-config="resource_group_name=rg-iaclab-tfstate-wus" `
  -backend-config="storage_account_name=stiaclabtfstatewus" `
  -backend-config="container_name=tfstate-wus" `
  -backend-config="key=dev.tfstate"
terraform plan
```

Each backend block sets `use_azuread_auth = true`, so this reads state
**as you** (Microsoft Entra ID) rather than with the storage account's
shared key - which needs the "Storage Blob Data Contributor" role on the
`tfstate` container (granted by `terraform/shared/state`). If `init`
complains that the backend configuration changed, add `-reconfigure`;
it accepts the new settings without moving any state.

Since this uses the same remote state the pipeline does, a `plan` you run
locally and a `plan` the pipeline runs will agree - there's exactly one
source of truth for what's actually deployed. Swap `dev` for `test`/`prod`
(and the matching `key=`) to work against those instead.

State storage is created by `terraform/shared/state`. Each chain keeps
its state in its own region (since 2026-10-01): dev, test and prod in
`rg-iaclab-tfstate-wus` / `stiaclabtfstatewus` / `tfstate-wus` (shown
above); prod-dr in `rg-iaclab-tfstate-cnc` / `stiaclabtfstatecnc` /
`tfstate-cnc`. The old copies in `rg-iaclab-tfstate` /
`stiaclabtfstated4zp8b` / `tfstate` are frozen backups - never use them
for these environments.

## Tearing an environment down

Nothing here destroys resources automatically - not on a schedule, not
after some idle period. An environment exists until someone deliberately
destroys it. To do that, initialize it as above, then:

```powershell
terraform destroy
```

This is manual and deliberate on purpose, same reasoning as the `prod`
approval gate - destruction should never happen silently.

What an idle environment costs today (stages 00-05): effectively
nothing, except prod's Basic database (about $5/month). VNets, subnets,
NSGs, peering and SQL logical servers are free; dev and test's databases
use Azure SQL's free offer; Log Analytics, flow logs, Traffic Analytics
and Key Vault are all billed by volume, and empty networks generate
almost none. That changes at the compute stage, when real traffic (and
VMs - Virtual Machines - billed by the hour) arrive.

Two things to know before destroying:

- **Always destroy through Terraform, not by deleting the resource group
  in the portal.** The Key Vault is soft-deleted and keeps its name
  reserved unless Terraform purges it (the provider is configured to),
  and the flow logs live in `rg-iaclab-networkwatcher-wus`, outside the
  environment's resource group - a portal delete of `rg-iaclab-<env>-wus` would leave
  them orphaned, still pointing at VNets that no longer exist.
- The next merge to `main` recreates anything destroyed, since the code
  still describes it. To retire an environment for good, remove it from
  the code and the pipeline too.
