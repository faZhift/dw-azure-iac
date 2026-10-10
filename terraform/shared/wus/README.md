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
