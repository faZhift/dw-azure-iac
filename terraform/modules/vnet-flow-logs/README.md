# terraform/modules/vnet-flow-logs — flow logs for a VNet no environment owns

Stage 08f (owner, 2026-10-12). The environments' VNets get their flow logs
from `modules/monitoring`; this is the same recipe for a VNet that lives in
another root - today, the Managed DevOps Pools' agent VNets
(`vnet-iaclab-cicd-wus` / `-cnc`, tier 0's `shared/cicd-<region>`).

Called by `terraform/shared/wus` and `terraform/shared/cnc` (tier 1), beside
each region's Network Watcher, in `rg-iaclab-networkwatcher-<region>`:

- the flow log is a child of the Network Watcher, so it lives in the
  watcher's resource group anyway;
- the raw-records account is key-less, so Terraform reads it with a data
  role. The pipeline's is granted on that resource group by tier 0
  (`terraform/shared/identity`, stage 08f PR 1). In a tier-0 root it would
  be the owner, who since stage 08g holds no standing data role.

## What it creates

| Resource | Name | Notes |
|---|---|---|
| Storage account | `var.storage_account_name` (`stiaclabflowlogscicd<region>`) | Raw flow records (Azure requires an account, in the VNet's region). GRS, TLS 1.2, no shared keys, no anonymous access. Firewall: the two agent subnets, the owner's PC, trusted Azure services (Network Watcher writes as one) |
| Diagnostic setting | `diag-to-log-iaclab-platform-wus` | `StorageDelete` only - Network Watcher writes constantly, so reads and writes would be noise; a delete means someone removing network evidence |
| Management lock | `lock-iaclab-cannotdelete` | CanNotDelete (CIS Foundations 9.3.9), as on prod's flow-log account |
| VNet flow log | `flowlog-<vnet name>` | Version 2 (byte and packet counts), `retention_days` (365 for the agent VNets), Traffic Analytics every 60 minutes into `log-iaclab-platform-wus` |

## Inputs worth knowing

- `vnet_id` and the Traffic Analytics workspace are **strings**, not data
  sources: planning Canada Central never reads West US, and planning a
  tier-1 root never reads tier 0.
- `firewall_default_action` is `Deny` (stage 08f PR 5, after a day of
  logs; `Allow` is the emergency switch). `admin_ip_address` must then be
  a real address: a precondition fails the plan otherwise, so the owner's
  PC is never shut out silently.

## Cost

Flow logs collected: the first 5 GB a month are free (the agents produce
well under that). Traffic Analytics: $2.30 per GB processed - cents to about
a dollar a month. Storage: cents.
