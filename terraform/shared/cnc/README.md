# terraform/shared/cnc — Canada Central shared infrastructure

One of the shared roots (see [../README.md](../README.md)). Touches
**only Canada Central**. First in the Canada Central chain: the pipeline
applies it (when it has changes) before `environments/prod-dr`, the
pre-staged Disaster Recovery copy of prod.

| Resource | Name | Why it's here |
|---|---|---|
| Network Watcher | `rg-iaclab-networkwatcher-cnc` / `NetworkWatcher_canadacentral` | prod-dr has flow logs, which attach to the region's Network Watcher; the monitoring module looks it up at plan time, so it must exist first. Free. |
| Pipeline agents (Managed DevOps Pool) | `rg-iaclab-cicd-cnc`: `mdp-iaclab-cicd-cnc`, `dc-iaclab-cicd-cnc` / `dcp-iaclab-cicd-cnc` (the project is also used by the West US pool), identity `id-iaclab-pipeline-cnc` | Azure VMs that run pipeline jobs and exist only while a job runs (stage 08; module [`agent-pool`](../../modules/agent-pool/README.md)). One per region so an outage in one never stops deployments. |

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
`vnet-iaclab-cicd-cnc`'s traffic: `stiaclabflowlogscicdcnc`, 365 days,
Traffic Analytics into `log-iaclab-platform-wus` (named by string, so a
Canada Central plan never reads West US).
