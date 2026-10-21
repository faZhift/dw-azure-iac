# modules/monitoring

One Log Analytics workspace per environment, plus the logging that makes
the networking module's deny-by-default design observable.

| Resource | Name (dev shown) | Why |
|---|---|---|
| Log Analytics workspace | `log-iaclab-dev-wus` | The single place every resource's logs land. Queried with KQL (Kusto Query Language), which reads a lot like SQL (Structured Query Language). 30-day retention - the minimum, and inside the free retention window. |
| NSG (Network Security Group) diagnostic settings | `diag-to-log-iaclab-dev-wus` on each of the 3 NSGs | **Which rule** matched, and **how often** (`NetworkSecurityGroupEvent`, `NetworkSecurityGroupRuleCounter`). |
| Flow-log storage account | `stiaclabflowlogsdevwus` | Azure requires raw flow logs to land in a storage account. Standard GRS (geo-redundant storage), HTTPS only, TLS (Transport Layer Security) 1.2 minimum, no anonymous access. |
| VNet (Virtual Network) flow logs | `flowlog-vnet-iaclab-dmz-dev-wus`, `flowlog-vnet-iaclab-internal-dev-wus` | **Every individual connection**: source, destination, port, allowed or denied, bytes. |
| Traffic Analytics (setting on each flow log) | - | Processes raw flow logs (JSON - JavaScript Object Notation - blobs, unreadable by eye) into the workspace every 60 minutes, so they can be queried and mapped. |
| Workspace diagnostic setting | `diag-to-log-iaclab-dev-wus` on the workspace itself | `Audit`: who queried the logs. Reading the audit trail is itself worth auditing. |
| VNet diagnostic settings | `diag-to-log-iaclab-dev-wus` on each of the 2 VNets | `VMProtectionAlerts`, the only category VNets offer: DDoS (Distributed Denial of Service) attack alerts for public IP addresses in the VNet. Silent until something has a public IP. |
| Flow-log storage delete lock (prod and prod-dr only: `storage_delete_lock`) | `lock-iaclab-cannotdelete` | A CanNotDelete lock (CIS Foundations 9.3.9): no tool can delete the account and its network evidence. Switched by each root's `storage_delete_locks`; off in dev and test so they stay easy to rebuild. Lifting it needs a PR and the owner's manual verification in the pipeline. |
| Flow-log storage diagnostic setting | `diag-to-log-iaclab-dev-wus` on the storage account's blob service | `StorageDelete` only: Network Watcher writes constantly (reads/writes would be noise); a delete means someone removing network evidence. |

## The diagnostics rule

Every resource in this project sends its **audit-level** logs (who did
what, security events, deletions) to its environment's workspace - not
exhaustive ones. Each resource's categories are chosen deliberately and
noisy ones are left out with a stated reason; `allLogs` is never used.
Check what a resource offers with
`az monitor diagnostic-settings categories list --resource <id>`.
Subscription-wide logs (the Activity Log, Terraform state storage) go to
the platform workspace instead - see `terraform/shared/README.md`.

The rule applies to **each resource on its own** - a setting on a parent
(say, a SQL server's `master` database) doesn't count for its children,
and every resource is either covered or listed with a reason. New
settings are proposed and agreed before they're added: useful
information, not duplicates or noise. Current exceptions, on purpose:

| Resource | Why no setting |
|---|---|
| SQL logical servers | Offer metrics only, no log categories (see the database module README) |
| `NWTA-...` data collection endpoint and rule | Created and managed by Azure for Traffic Analytics, not by Terraform |
| Flow-log storage account (the account itself) | Covered on its blob service, where the logs are; the account level offers only metrics |

## Secrets never stored: the workspace transformation (stage 07)

App Service's request log (`AppServiceHTTPLogs`) records each request's
`Cookie` header - and a cookie can be a secret: the review app's session
ID lets whoever holds it act as that session for up to 8 hours. The
stage 07-8d pre-flight (2026-10-21) found 28 full session IDs in prod's
workspace. Each workspace therefore has a **workspace transformation**
(`dcr-iaclab-workspace-<env>-<region>`): a data collection rule that
Azure Monitor runs on every row arriving without a rule of its own
(diagnostic settings), before it is stored. Its one data flow rewrites
`AppServiceHTTPLogs.Cookie` to the cookies' names only (`names only:
["dw_session","ARRAffinity"]`) - which cookies a request carried is still
evidence, their values are not kept.

- Transformation KQL (Kusto Query Language) allows only some functions -
  no `replace_regex` - so the rule uses `extract_all`; tested against
  prod's real rows before it was written.
- It is attached with `azapi_update_resource` (the workspace's
  `defaultDataCollectionRuleResourceId`): azurerm's own argument would
  make the workspace and the rule depend on each other.
- Only the workspace is transformed. The write-once archive still gets
  the raw lines - accepted as risk R-36: sessions expire (8 hours, a
  receiving party's 1), SQL stores only their hashes, and the app admits
  only the owner's PC and the agents.
- The rule's own diagnostic setting sends `LogErrors` (a failed
  transformation drops the row, so failures must be visible); its metrics
  - rows in, rows dropped, errors - are collected automatically.
- Free: transformations are charged only when they drop more than half
  of the incoming data.

## NSG logs vs flow logs - why both

NSG logs tell you *a rule is working* ("DenyAllInbound matched 40 times").
Flow logs tell you *who was knocking* ("203.0.113.9 tried port 22 on
10.0.1.4, denied"). Neither answers the other's question.

## The Network Watcher is shared, and not ours

Flow logs attach to a **Network Watcher**. Azure allows exactly one per
region per subscription, and would create one automatically - but only
*after* the first VNet exists in that region. This module looks the
watcher up at plan time, before anything exists, so it has to be there
first: `terraform/shared/wus` and `terraform/shared/cnc` create `NetworkWatcher_<region>` (Azure's
own naming convention, so Azure never adds a duplicate) in
`rg-iaclab-networkwatcher-<location_short>`.

Because it's shared by dev, test and prod, this module only *references*
it (a `data` block) and never manages it. If dev's Terraform owned it,
destroying dev would delete test's and prod's watcher too.

Why its resource group is in the same region as the watcher: a resource
group's region holds the metadata for everything in it. The original
North Central US setup used Azure's default `NetworkWatcherRG`; had
that pattern carried over, West US flow logs would have been
unmanageable during a North Central US outage.

Consequence worth knowing: flow logs are child resources of the watcher,
so they live in the watcher's resource group, **not** in the
environment's own resource group. They're still in the environment's Terraform state, so
`terraform destroy` still removes them - but deleting the environment's
resource group by hand in the portal would leave them orphaned.

**The watcher can't take two flow-log writes at once.** The first deploy
created both flow logs in parallel (a single `for_each` resource - and
Terraform always creates `for_each` instances concurrently). One
succeeded; the other hung and failed with a bare `InternalServerError`.
They're now two separate resources, the internal one `depends_on` the
DMZ one, so they're created one at a time. Keep it that way if you add a
third VNet: chain it after the previous flow log.

## Why the storage account name is passed in, not built

Every other name in this module is built from `workload_name` and
`environment`. Storage account names can't be: they're lowercase letters
and digits only (no hyphens), globally unique across all of Azure, and at
most 24 characters. `stiaclabflowlogs` + `test` + `ncus` was exactly 24 - a
formula that fits one environment can silently overflow for another, or
collide with a name someone else already took. Each environment states
its name explicitly, and the variable validates the format.

## Per-environment differences

| | dev | test | prod |
|---|---|---|---|
| Flow-log retention (raw, in storage) | 7 days | 7 days | 30 days |
| Workspace retention | 30 days | 30 days | 90 days |
| Workspace daily ingestion cap | 0.5 GB | 0.5 GB | 1.5 GB |

The daily cap is a cost guard: if a misconfigured resource floods the
workspace, ingestion stops for the rest of that day instead of running up
the bill. The trade-off is that logs after the cap is hit that day are
lost, so the caps sit far above this project's normal volume (megabytes
per day).

Same code, different settings - see `terraform/environments/*/main.tf`.

## Cost

Everything here is billed by volume (per GB - gigabyte - ingested,
recorded or processed), and volume tracks real traffic. With empty
networks the realistic total is cents per month. It starts to matter once
workloads (stage 07, compute) generate real traffic - Traffic Analytics' per-GB
processing charge is the largest piece, and switching its interval from
60 to 10 minutes raises it.

## Network firewall (stage 08f)

The flow-log storage account: `firewall_default_action`, `firewall_subnet_ids`, `admin_ip_address`. Every request still needs a Microsoft Entra ID identity with a role; the
firewall adds *where* it may come from: the two agent subnets
(`subnet-agents` in `vnet-iaclab-cicd-wus` / `-cnc` - either region's pool
may run any chain), the owner's PC (`ADMIN_IP_ADDRESS`: tier 0 and
break-glass runs) and Azure's trusted services. The default is **Deny**
(stage 08f PR 5, 2026-10-14), after a day of storage and Key Vault logs
showed every real caller is admitted; `Allow` is the emergency switch, by
PR. A plan without a valid `ADMIN_IP_ADDRESS` fails, so the PC is never
shut out silently.
Network Watcher writes as a trusted service, so the bypass is required.
