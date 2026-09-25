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
| 06 | Disaster Recovery (DR): a pilot-light copy of prod in the paired region, and a scheduled DR drill | planned |
| 07 | Compute / app: something that runs in the app subnet, and a decision on outbound internet access | planned |

---

## 05 — Data

- Azure SQL Database (serverless, using the free offer where it fits) in
  `subnet-data`, reachable only through a **private endpoint** (a private
  IP address inside the VNet, so the database has no public exposure).
  Private endpoints cost roughly $7–8/month each, which makes this the
  first stage with a real spending decision.
- Terraform writes each environment's connection string into that
  environment's Key Vault, so no connection string ever appears in code.
- The Key Vault may move behind a private endpoint in the same stage.

## 06 — Disaster Recovery

**Goal:** prove that prod could be rebuilt and serving in another region
if North Central US became unavailable, without ever interrupting
prod to test it. Comes directly after stage 05, because that's when
there's real data worth protecting.

**Pattern: pilot light.** Only the data is continuously kept in the DR
region. Everything else is built from code at failover or drill time.
That's the cheapest pattern that still gives a real recovery path, and
it fits the "don't spend until necessary" rule.

**DR region:** South Central US (`southcentralus`), North Central US's
official Azure paired region. Azure never updates paired regions at the
same time, and prioritizes restoring one of each pair in a wide outage.

### Prerequisites (changes to existing code)

| Change | Why | Effect on existing resources |
|---|---|---|
| Replace the hardcoded `-ncus` in every name with a region short-code variable | Two regions' globally unique names (Key Vault, storage) would otherwise collide | None, as long as the variable's value is `ncus` for existing environments: names come out identical, so nothing is recreated |
| Make the Network Watcher name come from the region | It's currently defaulted to `NetworkWatcher_northcentralus` | None |
| Make the Terraform state storage geo-redundant (GRS - Geo-Redundant Storage), or give the DR environment its own state storage in the DR region | Today all state lives in North Central US; if that region is down, Terraform can't run for **any** environment, including DR | In-place setting change on the bootstrap storage account, small cost increase |

### What gets built

- `terraform/environments/prod-dr/`: the same modules as prod, with
  `location = "southcentralus"`, its own state file, and
  **non-overlapping address ranges** (e.g. `10.8.0.0/16` and up).
- It must be **self-contained**: no reference of any kind to North Central
  US resources (no remote state lookups, no data sources, no peering to
  primary VNets). Otherwise it can't be deployed at the one moment it's
  needed, when the primary region is unreachable.
- **Data layer (always on):** decided once stage 05 exists. Either
  **geo-restore** from Azure SQL's automatically geo-copied backups
  (nearly free; recovery point roughly an hour behind, restore takes
  hours), or a **failover group** (a continuously updated replica, seconds
  behind, but roughly doubles database cost).
- **A `dr_test_mode` variable** that switches off real-world side effects
  (outbound emails, payments, partner APIs) and keeps scheduled jobs
  disabled, so a drill can never act on real customers.

### The DR drill (the actual deliverable)

A separate pipeline, run on demand or monthly, that never touches prod:

```
deploy prod-dr (dr_test_mode = true)
  → create a database COPY from the geo-replica / geo-backup
    (never promote the live replica: that breaks replication)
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
