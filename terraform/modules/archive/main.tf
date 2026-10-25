# One region's write-once archive (closes GAP-AU-IMMUTABLE and
# GAP-CP-IMMUTABLE-BACKUP once locked). Called by the root that owns its
# region (shared/wus, shared/cnc, shared/state for North Central US), so
# a region's outage only affects its own copy.
#
# What lands here (PR 2b): every production and shared resource's
# diagnostic logs - the same categories its setting already sends to Log
# Analytics, written by Azure Monitor into containers it creates itself
# (insights-logs-<category>, insights-activity-logs) - and a copy of each
# Terraform state file after every apply (container tfstate-archive).
# Azure Monitor only writes to a storage account in the source's own
# region, hence one archive per region.
#
# Owner's decisions (2026-10-16): names as below; Unlocked first, locked
# once a week of arrivals was verified (PR 2c, owner 2026-10-25); the
# archive's own blob logs are StorageRead + StorageDelete.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

resource "azurerm_resource_group" "archive" {
  name     = "rg-${var.workload_name}-archive-${var.location_short}"
  location = var.location

  tags = {
    workload            = var.workload_name
    purpose             = "write-once-archive"
    managedBy           = "terraform"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))
}

resource "azurerm_storage_account" "archive" {
  # Checkov findings accepted after review (same as the evidence accounts, owner 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall to the two agent subnets, the owner's PC and trusted Azure services (Azure Monitor writes through that bypass); access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads and deletes go to Log Analytics via a diagnostic setting
  name                = "st${var.workload_name}archive${var.location_short}"
  resource_group_name = azurerm_resource_group.archive.name
  location            = azurerm_resource_group.archive.location

  # Terraform refuses any plan that would delete it. Azure refuses too
  # while any version is inside its retention period, and the lock below
  # stops every other tool.
  lifecycle {
    prevent_destroy = true

    # A firewall that admits only the agent subnets would shut tier 0 and
    # every break-glass run out: no Deny without the owner's address.
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }

  account_kind             = "StorageV2" # Azure Monitor writes only to Standard accounts
  account_tier             = "Standard"
  account_replication_type = "GRS" # 3 more copies in the paired region: the log history outlives the loss of its region (REC-BIA finding F3)
  access_tier              = "Hot" # appended to every few minutes; append blobs can't move to a cooler tier anyway
  min_tls_version          = "TLS1_2"

  # Identity only: no shared keys, no local SFTP users, Entra ID in the
  # portal. Azure Monitor writes through the trusted-services path, not a
  # key.
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  local_user_enabled                = false
  allow_nested_items_to_be_public   = false
  infrastructure_encryption_enabled = true # second layer at rest; free; settable only at creation
  public_network_access_enabled     = true # restricted by network_rules below

  # Version-level WORM (write once, read many) for every blob in the
  # account. allow_protected_append_writes: Azure Monitor appends to one
  # file per category per hour (PT1H.json, an append blob); with it on,
  # new blocks may be added to the end of a protected file, while nothing
  # already written can be changed or deleted.
  #
  # Locked (PR 2c, owner 2026-10-25; Unlocked from 2026-10-16 to prove
  # the wiring): ONE-WAY. The policy can't be removed or shortened, only
  # lengthened; nothing written can be deleted for retention_days, by
  # anyone; and the account, which can be deleted only when empty, outlives
  # its last write by retention_days. Changed in place (the provider
  # allows exactly Unlocked -> Locked without replacing the account;
  # prevent_destroy fails any plan that would replace it). Not
  # retroactive: blobs written while Unlocked keep an unlocked policy
  # until they expire.
  immutability_policy {
    state                         = var.immutability_state
    period_since_creation_in_days = var.retention_days
    allow_protected_append_writes = true
  }

  blob_properties {
    versioning_enabled = true # required by version-level immutability

    # Soft delete (CIS Storage Services benchmark): covers anything
    # outside the retention period.
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  # Where requests may come from: the two agent subnets (state copies
  # from either region's pool), the owner's PC (tier 0 and break-glass
  # runs) and Azure's trusted services (Azure Monitor's diagnostic
  # settings, lifecycle management).
  network_rules {
    default_action             = var.firewall_default_action
    bypass                     = ["AzureServices"]
    ip_rules                   = local.firewall_admin_ip_valid ? [local.firewall_admin_ip] : []
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  # Confidential: logs hold callers' sign-in names and addresses, and
  # state copies hold the alert recipients and the owner's address
  # (REG-PROCESSING).
  tags = merge(azurerm_resource_group.archive.tags, { data_classification = "confidential" })
}

# Terraform state copies (PR 2b): the pipeline writes one per root after
# every apply, through a write-only role (no read, no delete) granted in
# tier 0. The log containers are created by Azure Monitor itself.
resource "azurerm_storage_container" "tfstate_archive" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  name                  = "tfstate-archive"
  storage_account_id    = azurerm_storage_account.archive.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# After the retention period: delete. Matches the 365-day log standard
# (STD-RETENTION); a version still under an immutability policy can't be
# deleted, so the rule waits one day past it.
resource "azurerm_storage_management_policy" "archive" {
  storage_account_id = azurerm_storage_account.archive.id

  rule {
    name    = "delete-after-retention"
    enabled = true

    filters {
      blob_types = ["appendBlob", "blockBlob"]
    }

    actions {
      base_blob {
        delete_after_days_since_creation_greater_than = var.retention_days + 1
      }
      version {
        delete_after_days_since_creation = var.retention_days + 1
      }
    }
  }
}

# Who read the archive, and any attempt to delete from it (owner,
# 2026-10-16). Writes are left out: Azure Monitor appends all day, and
# every write is itself the archived file. To Log Analytics only - never
# to the archive itself, which would log its own writes in a loop.
resource "azurerm_monitor_diagnostic_setting" "archive_blobs" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.archive.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageDelete" }
}

# CanNotDelete lock (CIS Foundations 9.3.9), same rule as the state and
# evidence accounts: lifting it needs the owner's manual verification in
# the pipeline.
resource "azurerm_management_lock" "archive" {
  count = var.storage_delete_lock ? 1 : 0

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.archive.id
  lock_level = "CanNotDelete"
  notes      = "Write-once archive of logs and state. Lift only by PR (storage_delete_locks = false in this region's root)."

  depends_on = [azurerm_storage_container.tfstate_archive, azurerm_storage_management_policy.archive, azurerm_monitor_diagnostic_setting.archive_blobs]
}
