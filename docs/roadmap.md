# Roadmap

Each stage lands as its own pull request (PR), goes through the PR dry
run, and deploys dev → test → prod on merge. Resource names are proposed
and approved before any stage is committed.

| Stage | Scope | Status |
|---|---|---|
| 00–02 | Foundations: tooling, CI/CD (Continuous Integration / Continuous Deployment) pipeline on a self-hosted agent, remote state bootstrap, one resource group per environment | ✅ deployed |
| 03 | Networking: DMZ (Demilitarized Zone) and internal VNets (Virtual Networks), app/data subnets, tiered NSGs (Network Security Groups) | ✅ deployed |
| 04 | Secrets and monitoring: Key Vault, Log Analytics, NSG rule logs, VNet flow logs + Traffic Analytics | ✅ deployed |
| 05 | Data: Azure SQL Database in the data subnet behind a private endpoint, connection string in Key Vault | next |
| 06 | Disaster Recovery (DR): backup-and-restore copy of prod in another allowed region via geo-restore, and a scheduled DR drill | planned |
| 07 | Compute / app: something that runs in the app subnet, and a decision on outbound internet access | planned |

---

## Subscription constraints that shape every stage

Checked 2026-09-25 against the live subscription:

- **Allowed regions.** An Azure Policy assignment on the Azure for
  Students subscription, "Allowed resource deployment regions", **denies**
  creating resources anywhere except: `northcentralus`, `westus`,
  `canadacentral`, `swedencentral`, `denmarkeast` (plus resources whose
  location is `global`, like Azure Front Door and Traffic Manager).
  **Set by Microsoft, not ETSU:** the assignment (`sys.regionrestriction`)
  was created by a Microsoft first-party provisioning app
  ("CABProvisioning", owned by Microsoft's own tenant) on 2026-09-21, the
  moment the subscription was created. It's part of the Azure for
  Students offer - don't try to remove it, even though subscription
  Owner technically has permission to delete policy assignments.
- **Azure SQL Database is restricted in North Central US.** Azure's SQL
  capabilities check for this subscription reports *"Provisioning is
  restricted in this region"* for North Central US, while `westus`,
  `canadacentral`, `swedencentral` and `denmarkeast` all report available.
  SQL Managed Instance is not restricted there, but costs far more.
  **Also Microsoft's, not ETSU's:** it comes from the SQL service itself,
  per subscription and region, not from any policy in the tenant.
  Microsoft doesn't publish per-subscription reasons - its docs only say
  "some subscriptions have limits to where they can create resources" -
  but in practice it's capacity management: credit-based offers
  (students, trials, sponsorships) get held back from regions where
  capacity is tight. Only Microsoft can lift it, via a **Region access**
  quota request (stage 05, option A), which Azure for Students isn't
  eligible for; ETSU's IT can't.

---

## 05 — Data

- **Azure SQL Database**, chosen 2026-09-25 over SQL Managed Instance: no
  instance-level features (Agent jobs, linked servers) are needed, it
  costs a fraction as much, and geo-restore only needs a free, instantly
  created logical server in the DR region rather than a pre-existing
  instance. Serverless, using the free offer where it fits,
  reachable only through a **private endpoint** in `subnet-data` (a
  private IP address inside the VNet, so the database has no public
  exposure). Private endpoints cost roughly $7–8/month each, which makes
  this the first stage with a real spending decision.
- **Open decision — where the database lives,** because of the North
  Central US restriction above:
  - **A. Ask Microsoft to lift it:** Azure portal → Help + support →
    Create a support request → "Service and subscription limits
    (quotas)" → problem type **SQL Database** → quota type **Region
    access** → location North Central US → expected consumption in
    vCores (virtual cores). Keeps everything in one region.
    **Not available on this subscription (checked 2026-09-25):** the
    portal blocks the request with "Your subscription isn't eligible for
    a quota increase. To request a quota increase, first upgrade to a
    Pay-As-You-Go subscription." (The Support REST API can't file it
    either - it only offers the DTUs and Servers subtypes for SQL.)
  - **B. Put the SQL server in `westus`:** a private endpoint must sit in
    the same region as the VNet, but the resource behind it can be in
    any region - so the endpoint stays in North Central US's
    `subnet-data` while the database runs in West US. Works today; adds
    cross-region latency (tens of milliseconds) to every query.
- **Backups: geo-redundant, for geo-restore** (the chosen DR approach -
  see stage 06). Azure SQL keeps automatic backups and, with
  geo-redundant backup storage, copies them to the region's paired
  region. Costs a little more than locally redundant backup storage.
- Terraform writes each environment's connection string into that
  environment's Key Vault, so no connection string ever appears in code.
- The Key Vault may move behind a private endpoint in the same stage.

## 06 — Disaster Recovery

**Goal:** prove that prod could be rebuilt and serving in another region
if North Central US became unavailable, without ever interrupting
prod to test it. Comes directly after stage 05, because that's when
there's real data worth protecting.

**Pattern: backup and restore.** Nothing runs in the DR region between
drills. Data comes back via **geo-restore** from Azure SQL's
geo-redundant backups (chosen 2026-09-25 over a failover group, which
would keep a live replica and roughly double database cost). Everything
else is built from code at failover or drill time. The cheapest pattern
that still gives a real recovery path.

Expected numbers: RPO (Recovery Point Objective) around an hour, since
geo-replicated backups lag the live database; RTO (Recovery Time
Objective) in hours, dominated by the restore itself. The drill
measures the real values.

**DR region: depends on where stage 05 puts the database.** The rule:
the DR region must differ from wherever the database actually runs - an
outage that takes out the database must not also take out its recovery
target. North Central US's official paired region, South Central US, is
**not in the subscription's allowed regions**, so DR uses a non-paired
region either way (the trade-off: Azure's staggered-update and
restore-priority guarantees only apply within a pair).

| Stage 05 outcome | Database runs in | DR region |
|---|---|---|
| A. Region access granted (needs a Pay-As-You-Go upgrade - see stage 05) | North Central US | **West US**, the only other allowed US region, so data stays in the country |
| B. Database placed in West US | West US | **Canada Central**, the nearest remaining allowed region; data leaves the US during DR |

Either way, the whole DR environment (network, Key Vault, monitoring,
later compute) goes to the DR region together, next to the restored
database.

### Prerequisites (changes to existing code)

| Change | Why | Effect on existing resources |
|---|---|---|
| Replace the hardcoded `-ncus` in every name with a region short-code variable | Two regions' globally unique names (Key Vault, storage) would otherwise collide | None, as long as the variable's value is `ncus` for existing environments: names come out identical, so nothing is recreated |
| Make the Network Watcher name come from the region | It's currently defaulted to `NetworkWatcher_northcentralus` | None |
| Give the DR environment its own state storage account in the DR region | Today all state lives in North Central US; if that region is down, Terraform can't run for **any** environment, including DR. (Geo-redundant storage alone would replicate to South Central US, which this subscription can't deploy to, so a failed-over account couldn't be managed.) | None - a new storage account, created by the bootstrap step |

### What gets built

- `terraform/environments/prod-dr/`: the same modules as prod, with
  `location` set to the DR region above, its own state file, and
  **non-overlapping address ranges** (e.g. `10.8.0.0/16` and up).
- It must be **self-contained**: no reference of any kind to North Central
  US resources (no remote state lookups, no data sources, no peering to
  primary VNets). Otherwise it can't be deployed at the one moment it's
  needed, when the primary region is unreachable.
- **Data layer:** geo-restore. Geo-restore can create the restored
  database in **any** region where a SQL server can be created, so the
  restore target just has to be one of the allowed regions.
- **A `dr_test_mode` variable** that switches off real-world side effects
  (outbound emails, payments, partner APIs) and keeps scheduled jobs
  disabled, so a drill can never act on real customers.

### The DR drill (the actual deliverable)

A separate pipeline, run on demand or monthly, that never touches prod:

```
deploy prod-dr (dr_test_mode = true)
  → geo-restore the latest geo-redundant backup into a NEW database
    in the DR region (prod's database is never touched)
  → run smoke tests against the DR region directly, not via prod's front door
  → record: time from start to serving (measured RTO - Recovery Time Objective)
            and replication lag (measured RPO - Recovery Point Objective)
  → terraform destroy
```

**Out of scope for now:** a global front door (Azure Front Door or
Traffic Manager) and a real planned failover. Both only make sense once
stage 07 gives prod something that serves requests.

## 07 — Compute / app

- A workload in `subnet-app`: a small VM (Virtual Machine), container, or
  App Service. Decided at the time.
- **The egress gap:** the NSGs deny all internet-bound traffic, so a VM
  couldn't even download updates. Options are a NAT (Network Address
  Translation) Gateway (roughly $30+/month) or tightly scoped outbound
  rules to specific Azure service tags.
- The app gets added to `prod-dr` and the DR drill, and the drill's smoke
  tests start exercising a real request path.
