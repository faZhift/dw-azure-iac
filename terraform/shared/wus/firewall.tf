# Network firewalls (stage 08f, owner 2026-10-12): the evidence account and the agent VNet's flow-log account admit only
# the two agent subnets (either region's pool may run any chain), the
# owner's PC (ADMIN_IP_ADDRESS: tier 0 and break-glass runs) and Azure's
# trusted services. "Deny" since stage 08f PR 5 (2026-10-14), after a day
# of storage and Key Vault logs showed every real caller is admitted.
# "Allow" here is the emergency switch, by PR.

# The owner's public IPv4 address. Set by the pipeline (TF_VAR_admin_ip_address,
# from the Library secret ADMIN_IP_ADDRESS in vg-iaclab-contacts); for a
# local plan, set TF_VAR_admin_ip_address yourself. Never in the repository.
variable "admin_ip_address" {
  description = "The owner's public IPv4 address (the PC agent), admitted through the firewalls."
  type        = string
  sensitive   = true
}

# External auditors' addresses, admitted through the EVIDENCE account's
# firewall only, for the length of an engagement (stage 08f PR 5). Set by
# the pipeline (TF_VAR_auditor_ip_addresses, from the Library secret
# AUDITOR_IP_ADDRESSES in vg-iaclab-contacts); none between engagements.
# Procedure: compliance/README.md, "Giving an auditor access".
variable "auditor_ip_addresses" {
  description = "External auditors' public IPv4 addresses or ranges, comma-separated, or none."
  type        = string
  sensitive   = true
  default     = "none"
}

locals {
  firewall_default_action = "Deny"

  # Strings, not data sources: planning this root never reads tier 0's
  # cicd roots or another region. [0] West US, [1] Canada Central.
  agent_subnet_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-wus/subnets/subnet-agents",
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-cnc/subnets/subnet-agents",
  ]
  # Showcase S-4a (owner, 2026-10-27): prod's review app reads this region's
  # public-showcase container through its subnet-app (Microsoft.Storage.Global
  # service endpoint since PR 07-7a). Its role (tier 0, S-4b) covers that
  # container alone; compliance-evidence stays the pipeline's and the owner's.
  review_app_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-internal-prod-wus/subnets/subnet-app"
}

# ---------------------------------------------------------------------
# Flow logs for the agents' VNet (stage 08f, owner 2026-10-12): vnet-iaclab-
# cicd-wus belongs to tier 0 (terraform/shared/cicd-wus), but its flow log
# is a child of this region's Network Watcher and its key-less account is
# read with the pipeline's data role, granted on this resource group by
# tier 0 - so both live here. 365 days: the most privileged network.
# ---------------------------------------------------------------------

module "agent_vnet_flow_logs" {
  source = "../../modules/vnet-flow-logs"

  archive_storage_account_id = module.archive.storage_account_id

  workload_name              = "iaclab"
  location                   = azurerm_network_watcher.wus.location
  resource_group_name        = azurerm_resource_group.network_watcher_wus.name
  network_watcher_name       = azurerm_network_watcher.wus.name
  vnet_name                  = "vnet-iaclab-cicd-wus"
  vnet_id                    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-cicd-wus" # a string: planning this root never reads tier 0
  storage_account_name       = "stiaclabflowlogscicdwus"
  retention_days             = 365
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id
  traffic_analytics_workspace = {
    workspace_guid = azurerm_log_analytics_workspace.platform.workspace_id
    region         = azurerm_log_analytics_workspace.platform.location
    resource_id    = azurerm_log_analytics_workspace.platform.id
  }
  storage_delete_lock = local.storage_delete_locks
  tags                = merge(azurerm_resource_group.network_watcher_wus.tags, { purpose = "agent-vnet-flow-logs", managedBy = "terraform" })

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}
