# Monitoring: one Log Analytics workspace per environment as the single
# place every resource's logs land, plus VNet (Virtual Network) flow logs
# and NSG (Network Security Group) rule logs so the deny-by-default
# network from the networking module is actually observable. See
# terraform/modules/monitoring/README.md for the reasoning.

terraform {
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
    }
    # Microsoft's provider for calling any Azure API directly. Needed only
    # to attach the workspace transformation below: azurerm's own argument
    # for it would make the workspace and the rule depend on each other.
    azapi = {
      source = "Azure/azapi"
    }
  }
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.workload_name}-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018" # pay-per-GB (gigabyte) ingested - the only current SKU for new workspaces
  retention_in_days   = var.log_retention_days
  daily_quota_gb      = var.log_daily_quota_gb
  # Entra ID ingestion only: no workspace-key (shared key) senders. Every
  # diagnostic setting and traffic analytics already use Entra ID (Azure
  # Policy: "block non-Azure Active Directory based ingestion", 2026-10-08).
  local_authentication_enabled = false
  tags                         = local.common_tags

  lifecycle {
    # Set by azapi_update_resource.workspace_transformation below, which
    # attaches the rule after both exist.
    ignore_changes = [data_collection_rule_id]
  }
}

# ---------------------------------------------------------------------
# Workspace transformation (stage 07, PR 07-8d1): App Service's request
# log (AppServiceHTTPLogs) records each request's Cookie header, so the
# review app's session IDs - bearer secrets for up to 8 hours - were
# being stored for 365 days (found 2026-10-21: 28 full IDs). The rule
# keeps the cookies' NAMES (which cookies a request carried is still
# evidence) and drops their values before the workspace stores the row.
# Transformations act on the workspace only: the write-once archive
# still receives the raw lines (accepted, risk register R-36 - the
# sessions they carry expire, and SQL keeps only their hashes).
# Free: the charge applies only when a rule drops over half the data.
# ---------------------------------------------------------------------

resource "azurerm_monitor_data_collection_rule" "workspace" {
  name                = "dcr-${var.workload_name}-workspace-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  kind                = "WorkspaceTransforms"
  description         = "Drops cookie values from AppServiceHTTPLogs before they are stored (session IDs are secrets). Managed in terraform/modules/monitoring."

  destinations {
    log_analytics {
      name                  = "workspace"
      workspace_resource_id = azurerm_log_analytics_workspace.this.id
    }
  }

  # "dw_session: 3f9c...; ARRAffinity: ..." becomes
  # 'names only: ["dw_session","ARRAffinity"]'. Transformations allow
  # only some KQL functions (no replace_regex), hence extract_all;
  # tested against the prod workspace's real rows on 2026-10-21.
  data_flow {
    streams       = ["Microsoft-Table-AppServiceHTTPLogs"]
    destinations  = ["workspace"]
    transform_kql = "source | extend Cookie = iif(isempty(Cookie), Cookie, strcat(\"names only: \", tostring(extract_all(@\"(?:^|;)\\s*([^:=;\\s]+)\\s*[:=]\", Cookie))))"
  }

  tags = local.common_tags
}

# The workspace's "default data collection rule": the one Azure runs on
# everything that arrives without a rule of its own (diagnostic settings).
resource "azapi_update_resource" "workspace_transformation" {
  type        = "Microsoft.OperationalInsights/workspaces@2023-09-01"
  resource_id = azurerm_log_analytics_workspace.this.id

  body = {
    properties = {
      defaultDataCollectionRuleResourceId = azurerm_monitor_data_collection_rule.workspace.id
    }
  }
}

# The rule's own errors (a transformation that fails drops the row):
# category LogErrors, owner-approved 2026-10-21. Its metrics (rows in,
# rows dropped, transformation errors) are collected automatically.
resource "azurerm_monitor_diagnostic_setting" "data_collection_rule" {
  name                       = "diag-to-log-dcr-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_monitor_data_collection_rule.workspace.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "LogErrors"
  }
}

# Who queried this workspace. Reading the audit trail is itself worth
# auditing. SummaryLogs and Jobs are workspace housekeeping - left out.
resource "azurerm_monitor_diagnostic_setting" "workspace" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_log_analytics_workspace.this.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "Audit"
  }
}

# ---------------------------------------------------------------------
# NSG rule logs: WHICH rule matched, and how often. Complements flow
# logs below, which record each individual connection.
# ---------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "nsg" {
  for_each = var.nsg_ids

  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = each.value
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "NetworkSecurityGroupEvent" # which rule applied to which subnet/NIC
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter" # how many times each rule matched
  }
}

# VNets offer one log category: VMProtectionAlerts - DDoS (Distributed
# Denial of Service) attack alerts for public IP addresses inside the
# VNet (start, mitigation, end). Security events, rare by nature; silent
# until something in the VNet has a public IP (stage 07 at the earliest).
resource "azurerm_monitor_diagnostic_setting" "vnet" {
  for_each = {
    dmz      = var.dmz_vnet.id
    internal = var.internal_vnet.id
  }

  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = each.value
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "VMProtectionAlerts"
  }
}

# ---------------------------------------------------------------------
# VNet flow logs. Raw records go to a storage account (Azure requires
# one); Traffic Analytics then processes them into the workspace above
# so they can be queried instead of read as raw JSON (JavaScript Object
# Notation) blobs.
# ---------------------------------------------------------------------

# The firewall's owner address (stage 08f): used only when it is an address.
locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))
}

resource "azurerm_storage_account" "flow_logs" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall (stage 08f) to the two agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads, writes and deletes go to Log Analytics via a diagnostic setting
  #checkov:skip=CKV2_AZURE_38:Raw flow-log files are telemetry; prod and prod DR accounts carry a CanNotDelete lock
  #checkov:skip=CKV2_AZURE_41:No SAS tokens can be issued for this account: shared keys are off
  name                     = var.flow_log_storage_account_name
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS" # geo-redundant: 3 more copies in the paired region (dev 2026-10-09, all 2026-10-14)

  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2" # Transport Layer Security
  allow_nested_items_to_be_public = false    # no anonymous blob access, ever
  # Identity only, in every environment (dev 2026-10-07, the rest
  # 2026-10-13). Network Watcher writes with Azure's trusted-service
  # token; Terraform reads with Entra ID (storage_use_azuread in each
  # root). Guardrail G4 (terraform/shared/subscription) refuses any
  # storage account with shared keys on.
  shared_access_key_enabled = false

  # Where requests may come from (stage 08f): the two agent subnets, the
  # owner's PC and Azure's trusted services (flow logs, diagnostics) -
  # enforced once firewall_default_action is Deny.
  network_rules {
    default_action             = var.firewall_default_action
    bypass                     = ["AzureServices"]
    ip_rules                   = local.firewall_admin_ip_valid ? [local.firewall_admin_ip] : []
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = local.common_tags

  lifecycle {
    # A firewall that admits only the agent subnets would shut tier 0 and
    # every break-glass run out: no Deny without the owner's address.
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }
}

# Identity-based access to the flow-log account for whoever runs Terraform.
# Shared keys are off, so Terraform reads the account's blob settings with
# Entra ID (storage_use_azuread = true in each root), which needs a
# data-plane role. Network Watcher itself writes with Azure's
# trusted-service token - it needs no role here (seen on the agent VNet's
# key-less account, 2026-10-13: PutBlock and PutBlockList signed OAuth).
# Stage 08c (owner, 2026-10-10): tier-1 code no longer grants data roles to
# "whoever runs Terraform" - that was the owner while the pipeline ran as the
# owner, and would become the pipeline identity granting itself. The
# pipeline identities' roles AND the owner's existing ones are defined in
# terraform/shared/identity (tier 0). destroy = false: only Terraform's
# record is dropped here; the assignment stays in Azure, adopted by tier 0.
removed {
  from = azurerm_role_assignment.flow_logs_blob_contributor

  lifecycle {
    destroy = false
  }
}

# Only deletes. Network Watcher writes flow logs here continuously, so
# reads and writes would be pure noise; a delete means someone removing
# network evidence.
resource "azurerm_monitor_diagnostic_setting" "flow_log_storage" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = "${azurerm_storage_account.flow_logs.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "StorageDelete"
  }
}

# Delete lock (CIS Foundations 9.3.9): stops the portal, the CLI or a
# stray Terraform change deleting the account and the network evidence in
# it. Its children (the diagnostic setting above) can't be deleted while
# it's on; depends_on makes Terraform delete the lock first when the
# switch is turned off in the same PR. See terraform/shared/state/main.tf.
resource "azurerm_management_lock" "flow_logs" {
  count = var.storage_delete_lock ? 1 : 0

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.flow_logs.id
  lock_level = "CanNotDelete"
  notes      = "Network flow-log evidence. Lift only by PR (storage_delete_locks = false in this environment's main.tf)."

  depends_on = [azurerm_monitor_diagnostic_setting.flow_log_storage]
}

# The region's Network Watcher: one per region per subscription, shared
# by dev/test/prod, so it's created by terraform/shared/<region> (not by any
# environment) and only referenced here. It must already exist when this
# plans - Azure would only auto-create one after the first VNet exists.
# Name follows Azure's own convention; its resource group is in the same
# region as the watcher, so an outage elsewhere can't freeze it. See
# README.md.
data "azurerm_network_watcher" "this" {
  name                = "NetworkWatcher_${var.location}"
  resource_group_name = "rg-${var.workload_name}-networkwatcher-${var.location_short}"
}

# Two separate resources rather than one for_each over both VNets, on
# purpose: Terraform creates for_each instances IN PARALLEL, and the
# shared Network Watcher does not reliably handle two flow-log writes at
# once. Stage 04's first deploy submitted both within 0.1s of each other;
# one succeeded, the other hung and failed with a bare
# "InternalServerError". depends_on below forces them one at a time.
#
# Flow logs are child resources of the Network Watcher, so they live in
# ITS resource group (NetworkWatcherRG), not this environment's. Still
# tracked in this environment's state, so `terraform destroy` still
# removes them.

resource "azurerm_network_watcher_flow_log" "dmz" {
  #checkov:skip=CKV_AZURE_12:Retention is per environment: prod and prod DR 365 days (their main.tf), dev and test 7 days (no audit evidence; owner, 2026-10-06)
  name                 = "flowlog-${var.dmz_vnet.name}"
  network_watcher_name = data.azurerm_network_watcher.this.name
  resource_group_name  = data.azurerm_network_watcher.this.resource_group_name
  location             = data.azurerm_network_watcher.this.location

  target_resource_id = var.dmz_vnet.id
  storage_account_id = azurerm_storage_account.flow_logs.id
  enabled            = true
  version            = 2 # v2 adds byte/packet counts per flow

  retention_policy {
    enabled = true
    days    = var.flow_log_retention_days
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = azurerm_log_analytics_workspace.this.workspace_id
    workspace_region      = azurerm_log_analytics_workspace.this.location
    workspace_resource_id = azurerm_log_analytics_workspace.this.id
    interval_in_minutes   = 60 # 10 is also allowed, and costs more
  }

  tags = local.common_tags
}

# Identical to "dmz" above except the target - keep the two in sync.
resource "azurerm_network_watcher_flow_log" "internal" {
  #checkov:skip=CKV_AZURE_12:Retention is per environment: prod and prod DR 365 days (their main.tf), dev and test 7 days (no audit evidence; owner, 2026-10-06)
  name                 = "flowlog-${var.internal_vnet.name}"
  network_watcher_name = data.azurerm_network_watcher.this.name
  resource_group_name  = data.azurerm_network_watcher.this.resource_group_name
  location             = data.azurerm_network_watcher.this.location

  target_resource_id = var.internal_vnet.id
  storage_account_id = azurerm_storage_account.flow_logs.id
  enabled            = true
  version            = 2

  retention_policy {
    enabled = true
    days    = var.flow_log_retention_days
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = azurerm_log_analytics_workspace.this.workspace_id
    workspace_region      = azurerm_log_analytics_workspace.this.location
    workspace_resource_id = azurerm_log_analytics_workspace.this.id
    interval_in_minutes   = 60
  }

  tags = local.common_tags

  # One at a time - see the comment above the "dmz" resource.
  depends_on = [azurerm_network_watcher_flow_log.dmz]
}

# dev already has the DMZ flow log in state under the old for_each
# address. This tells Terraform it's the same resource under a new name,
# so it's re-labelled in state instead of destroyed and recreated.
# Harmless no-op in test/prod, which never had the old address.
moved {
  from = azurerm_network_watcher_flow_log.vnet["dmz"]
  to   = azurerm_network_watcher_flow_log.dmz
}

locals {
  common_tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
    # POL-DATA class, set per environment (audited by Azure Policy).
    data_classification = var.data_classification
  }
}
