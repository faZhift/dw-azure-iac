# terraform/modules/agent-pool — pipeline agents (Managed DevOps Pools)

One region's **Managed DevOps Pool**: Azure DevOps pipeline agents that
are Azure virtual machines (VMs), created when a pipeline job needs one and
deleted afterwards. Nothing runs - and nothing is billed - while no
pipeline is running. Called once by each region's **tier-0** runner root
([`../../shared/cicd-wus`](../../shared/cicd-wus/README.md),
[`../../shared/cicd-cnc`](../../shared/cicd-cnc/README.md); moved there
from `shared/wus` and `shared/cnc` in stage 08d, so the pipeline can't
change its own runners or identities), so each region has a complete,
independent pool. Roadmap: stage 08 in
[docs/roadmap.md](../../../docs/roadmap.md).

| Resource | Name (`<r>` = wus / cnc) | Purpose |
|---|---|---|
| Resource group | `rg-iaclab-cicd-<r>` | Holds the rest; same region as its contents |
| User-assigned managed identity | `id-iaclab-pipeline-<r>` | The pipeline's identity on this pool's agents (`az login --identity`). No secret, no App Registration. Permissions are granted separately (stage 08b) |
| Dev Center | `dc-iaclab-cicd-<r>` | Required parent of the project; free. **Canada Central only**: Dev Center isn't offered in West US, so the West US pool uses Canada Central's project (`dev_center_project_id`; Microsoft allows a project in another region) |
| Dev Center project | `dcp-iaclab-cicd-<r>` | Required parent of the pool; free |
| Managed DevOps Pool | `mdp-iaclab-cicd-<r>` | The agent pool. Same name in Azure DevOps (Organization settings → Agent pools) |
| Azure Compute Gallery (stage 08e) | `gal_iaclab_cicd_<r>` | This region's golden agent images. Gallery names allow no hyphens |
| Image definition (stage 08e) | `img-iaclab-agent-ubuntu2404-arm64` | ARM64, Generation 2, Linux, generalized; publisher `iaclab`, offer `cicd-agent`, SKU `ubuntu-24_04-arm64`. Versions are built by Packer on the owner's PC (tier 0) |
| Role assignment (stage 08e) | Compute Gallery Image Reader → `DevOpsInfrastructure` | Managed DevOps Pools' own service principal must read the gallery, or a pool using it fails |
| Virtual network (stage 08f) | `vnet-iaclab-cicd-<r>` (`10.20.0.0/24` wus, `10.21.0.0/24` cnc) | The agents' own network, so the firewalls can admit it. Clear of the environments' 10.0-10.9 ranges and of `172.17.0.0/16` (used by Managed DevOps Pools). **No delete lock**: Microsoft warns a failed pool update then can't remove its link from the subnet |
| Subnet (stage 08f) | `subnet-agents` (`/27`) | Delegated to `Microsoft.DevOpsInfrastructure/pools`. Service endpoints `Microsoft.Storage.Global` (storage in any region - the state primary is in North Central US), `Microsoft.KeyVault`, `Microsoft.Sql` (same region only). Default outbound access stated on (no NAT gateway, about $37/month per region) |
| Network security group (stage 08f) | `nsg-agents-cicd-<r>` | `DenyAllInbound` (agents only call out); outbound open, for now |
| Role assignments (stage 08f) | Reader and `role-iaclab-mdp-subnet-join` → `DevOpsInfrastructure`, on the VNet | Lets the pool service join the subnet and link it to the pool - five actions instead of the Network Contributor in Microsoft's how-to (role defined in `terraform/shared/identity`) |

## Pool settings (owner, 2026-10-09)

| Setting | Value | Why |
|---|---|---|
| Image | The golden agent image (stage 08e, [images/agent](../../../images/agent/README.md)): `img-iaclab-agent-ubuntu2404-arm64`, the exact version in `scripts/toolchain/versions.env` (`AGENT_IMAGE_VERSION`) - Canada Central's built by Packer, West US's a Terraform copy of it (`image_source_version_id`). Before 08e (`image_version = null`): Canonical Ubuntu 24.04 ARM64 `latest` | The subscription's default pool quota is ARM64-only (Dpsv5 families, 5 vCPUs). A pinned version changes only by pull request, and rolls back the same way |
| Agent size | `Standard_D2ps_v5` (2 vCPUs, 8 GiB) | About $0.09/hour while a job runs |
| Maximum agents | 1 | The organization has one free self-hosted parallel job |
| Agent mode | Stateful, 15-minute grace period, 4-hour maximum life | One run's stages reuse one VM (one boot per run, not per stage); no VM lives long enough to drift |
| Standby agents | None | Zero VMs while idle - the point of the move |
| Projects | `dw-azure-iac` only | Least privilege: no other project in the organization can use the pool |
| Permissions | Inherited from the organization | No personal account name in the repository |
| Network (stage 08f) | `subnet-agents` in `vnet-iaclab-cicd-<r>` (`subnet_id`) | The firewalls admit the agents by subnet; set one deploy after the subnet and the pool service's roles existed |
| Interactive sign-in | Off (Azure's default, so not written out: Azure doesn't return defaults and the plan would never be clean) | Agents only run pipeline jobs |

## Logs

| Resource | Diagnostic setting | Categories |
|---|---|---|
| Dev Center | `diag-to-log-iaclab-platform-wus` | DataplaneAuditEvent, ResourceOperation, AgentHealthStatus, ConnectionEvent, Usage (the last three describe Dev Boxes, which aren't used, so they stay empty) |
| Pool | `diag-to-log-iaclab-platform-wus` | ProvisioningLogs (each agent VM's creation and deletion, with errors; table `MDPResourceLog`) |
| Virtual network (stage 08f) | `diag-to-log-iaclab-platform-wus` | VMProtectionAlerts (its only category). Its traffic: VNet flow logs, beside each region's Network Watcher (`shared/wus`, `shared/cnc`) |
| Network security group (stage 08f) | `diag-to-log-iaclab-platform-wus` | NetworkSecurityGroupEvent, NetworkSecurityGroupRuleCounter |

The resource group, identity, Dev Center project, gallery and image
definition have no log categories; their changes reach the Activity Log.

## Cost

Compute only while a job runs: about 30-45 agent-hours a month at today's
pipeline volume, plus grace periods - roughly **$5-8/month**, $0 idle.
Dev Center, project, identity and resource group are free. So are the
gallery and the image definition; each image version stores a snapshot
(cents a month per version per region).
