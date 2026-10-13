# VNet flow logs for one virtual network that no environment owns - the
# Managed DevOps Pools' agent VNets (stage 08f, owner 2026-10-12). The
# environments' own VNets get theirs from terraform/modules/monitoring;
# this is the same recipe for a VNet in another root:
#   - a key-less storage account for the raw records (Azure requires one,
#     in the VNet's region), firewalled like every other account;
#   - its delete log and CanNotDelete lock (network evidence);
#   - the flow log, with Traffic Analytics into the platform workspace so
#     the records can be queried.
#
# Called by terraform/shared/wus and terraform/shared/cnc (tier 1), beside
# each region's Network Watcher, in its resource group: the account is
# key-less, so Terraform reads it with a data role, and the pipeline's is
# granted on that resource group by tier 0 (terraform/shared/identity,
# stage 08f PR 1). A tier-0 root would need the owner to hold a standing
# data role, which stage 08g removed.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

locals {
  admin_ip       = trimspace(var.admin_ip_address)
  admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.admin_ip)))
}

resource "azurerm_storage_account" "flow_logs" {
  #checkov:skip=CKV_AZURE_35:Stage 08f observation day: firewall rules written with default Allow until storage logs prove every caller is covered; Deny follows in the next 08f pull requests
  # Checkov findings accepted after review (owner, 2026-10-12; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall (stage 08f) to the two agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob deletes go to Log Analytics via a diagnostic setting
  #checkov:skip=CKV2_AZURE_38:Raw flow-log files are telemetry; the account carries a CanNotDelete lock
  #checkov:skip=CKV2_AZURE_41:No SAS tokens are issued for this account (shared keys are off)
  name                     = var.storage_account_name
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS" # geo-redundant, as the environments' accounts are moving to

  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  # Key-less from the start (owner's rule). Network Watcher writes with
  # Azure's trusted-service token when keys are off (Network Watcher FAQ):
  # it needs no role, only the trusted-services bypass below.
  shared_access_key_enabled = false

  # The firewall: the two agent subnets, the owner's PC and Azure's trusted
  # services - Network Watcher among them, which is why bypass is required
  # here. Enforced once firewall_default_action is Deny.
  network_rules {
    default_action             = var.firewall_default_action
    bypass                     = ["AzureServices"]
    ip_rules                   = local.admin_ip_valid ? [local.admin_ip] : []
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = var.tags

  lifecycle {
    # A firewall that admits only the agent subnets would shut tier 0 and
    # every break-glass run out: no Deny without the owner's address.
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }
}

# Only deletes: Network Watcher writes here continuously, so reads and
# writes would be noise; a delete means someone removing network evidence.
resource "azurerm_monitor_diagnostic_setting" "flow_log_storage" {
  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = "${azurerm_storage_account.flow_logs.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "StorageDelete"
  }
}

# Delete lock (CIS Foundations 9.3.9), as on prod's flow-log account.
# depends_on: Terraform removes the lock first if the account is ever
# deliberately destroyed in the same change.
resource "azurerm_management_lock" "flow_logs" {
  count = var.storage_delete_lock ? 1 : 0

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.flow_logs.id
  lock_level = "CanNotDelete"
  notes      = "Network flow-log evidence (agent VNet). Lift only by PR (storage_delete_locks in this root's main.tf)."

  depends_on = [azurerm_monitor_diagnostic_setting.flow_log_storage]
}

# The flow log is a child of the region's Network Watcher, so it lives in
# the watcher's resource group - the same one as the account above.
resource "azurerm_network_watcher_flow_log" "this" {
  name                 = "flowlog-${var.vnet_name}"
  network_watcher_name = var.network_watcher_name
  resource_group_name  = var.resource_group_name
  location             = var.location

  target_resource_id = var.vnet_id
  storage_account_id = azurerm_storage_account.flow_logs.id
  enabled            = true
  version            = 2 # v2 adds byte/packet counts per flow

  retention_policy {
    enabled = true
    days    = var.retention_days
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = var.traffic_analytics_workspace.workspace_guid
    workspace_region      = var.traffic_analytics_workspace.region
    workspace_resource_id = var.traffic_analytics_workspace.resource_id
    interval_in_minutes   = 60 # 10 is also allowed, and costs more
  }

  tags = var.tags
}
