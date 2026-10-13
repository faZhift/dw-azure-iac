# terraform/shared/wus — West US shared infrastructure

One of the shared roots (see [../README.md](../README.md)). Touches
**only West US**, so an outage elsewhere never blocks it, and it never
blocks anything outside West US. First in the West US chain: the
pipeline applies it (when it has changes) before dev, test and prod.

| Resource | Name | Why it's here |
|---|---|---|
| Network Watcher | `rg-iaclab-networkwatcher-wus` / `NetworkWatcher_westus` | One per region per subscription, shared by dev, test and prod. The monitoring module looks it up at plan time, so it must exist before them. Azure's own naming convention, so Azure never creates a duplicate. |
| Pipeline agents (Managed DevOps Pool) | `rg-iaclab-cicd-wus`: `mdp-iaclab-cicd-wus`, identity `id-iaclab-pipeline-wus`; its Dev Center project is Canada Central's `dcp-iaclab-cicd-cnc` (Dev Center isn't offered in West US), referred to by ID string | Azure VMs that run pipeline jobs and exist only while a job runs (stage 08; module [`agent-pool`](../../modules/agent-pool/README.md)). One per region so an outage in one never stops deployments. |
| Platform log workspace | `rg-iaclab-platform-wus` / `log-iaclab-platform-wus` (90-day retention, 1.5 GB/day cap) | Subscription-wide audit logs that belong to no one environment: the Activity Log ([`../subscription`](../subscription/README.md)) and the state accounts' logs ([`../state`](../state/README.md)). Lives outside the environments so it survives any of them being destroyed or rebuilt. |

Each resource group is in the same region as what it holds: a resource
group's region stores its resources' metadata, and if that region is
down nothing in the group can be changed.

## Network firewall and agent VNet flow logs (stage 08f)

The evidence account and the agent VNet's flow-log account (`firewall.tf`). Every request still needs a Microsoft Entra ID identity with a role; the
firewall adds *where* it may come from: the two agent subnets
(`subnet-agents` in `vnet-iaclab-cicd-wus` / `-cnc` - either region's pool
may run any chain), the owner's PC (`ADMIN_IP_ADDRESS`: tier 0 and
break-glass runs) and Azure's trusted services. The default is **Deny**
(stage 08f PR 5, 2026-10-14), after a day of storage and Key Vault logs
showed every real caller is admitted; `Allow` is the emergency switch, by
PR. A plan without a valid `ADMIN_IP_ADDRESS` fails, so the PC is never
shut out silently.

`module "agent_vnet_flow_logs"` (`modules/vnet-flow-logs`) records
`vnet-iaclab-cicd-wus`'s traffic: `stiaclabflowlogscicdwus`, 365 days,
Traffic Analytics into `log-iaclab-platform-wus`. It lives here, beside
the Network Watcher, because the account is key-less and the pipeline's
data role for it is granted on this resource group (tier 0).

Auditors reach the evidence account only from their own addresses,
admitted for the length of an engagement through the Library secret
`AUDITOR_IP_ADDRESSES` (`var.auditor_ip_addresses`, evidence only) - see
[compliance/README.md](../../../compliance/README.md), "Giving an auditor
access".
