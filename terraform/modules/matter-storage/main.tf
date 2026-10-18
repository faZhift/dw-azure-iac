# Matter storage (stage 07, ADR-0014): one environment's matter account -
# one container per matter, each encrypted with the matter's own key
# through an encryption scope that is the container's only scope, legal
# holds placed and released by pull request. See README.md.
#
# Order, enforced by references: account key -> account (customer-managed
# key at account level, which Azure requires before any scope may use one)
# -> matter key -> encryption scope -> container -> legal hold. No file is
# ever written under another key.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))

  # Matters whose data still exists: everything not yet disposed. A
  # disposed matter keeps its register entry (the record behind its
  # destruction certificate) but loses its container, scope and key.
  live_matters = { for id, m in var.matters : id => m if m.status != "disposed" }
  held_matters = { for id, m in local.live_matters : id => m if m.legal_hold.on }

  # The cryptoperiod (STD-CRYPTO section 4): rotate every 365 days, every
  # version expires after two years, a notice 30 days before.
  rotate_after  = "P365D"
  expire_after  = "P730D"
  notify_before = "P30D"
  # The first version's expiry (later versions get theirs from the
  # rotation policy; ignored once set, so rotation doesn't show as drift).
  first_expiry = "2028-10-18T00:00:00Z"
}

# ---- The account's own key: protects only what is outside the matter
# ---- scopes. Same rules as the matter keys.
resource "azurerm_key_vault_key" "account" {
  #checkov:skip=CKV_AZURE_112:Software-protected key (decision D10, Standard vault); HSM-protected keys when a client contract or PCI scope requires them
  name            = "key-matter-account"
  key_vault_id    = var.key_vault_id
  key_type        = "RSA"
  key_size        = 3072
  key_opts        = ["wrapKey", "unwrapKey"]
  expiration_date = local.first_expiry

  rotation_policy {
    automatic {
      time_after_creation = local.rotate_after
    }
    expire_after         = local.expire_after
    notify_before_expiry = local.notify_before
  }

  lifecycle {
    ignore_changes = [expiration_date]
  }
}

resource "azurerm_storage_account" "matter" {
  # Checkov findings accepted after review (as for the evidence accounts, owner 2026-10-06):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall to the agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month): the firewall admits the agent subnets (and, from PR 07-7, the app subnet) through free service endpoints
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads, writes and deletes go to Log Analytics via a diagnostic setting
  name                = "st${var.workload_name}matter${var.environment}${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.replication_type
  min_tls_version          = "TLS1_2"

  # Identity only: no shared keys, no local SFTP users, Entra ID by default.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  local_user_enabled              = false
  allow_nested_items_to_be_public = false
  # Second layer of encryption at rest, under every matter scope too;
  # settable only when the account is created.
  infrastructure_encryption_enabled = true

  # The identity Azure Storage uses to reach the keys (tier 0, PR 07-4;
  # Key Vault Crypto Service Encryption User on the keys resource group).
  identity {
    type         = "UserAssigned"
    identity_ids = [var.storage_identity_id]
  }

  # Customer-managed key at account level (versionless: rotation is
  # picked up by itself).
  customer_managed_key {
    key_vault_key_id          = azurerm_key_vault_key.account.versionless_id
    user_assigned_identity_id = var.storage_identity_id
  }

  public_network_access_enabled = true

  blob_properties {
    # A deleted container or file can be restored for 7 days - which is
    # also the first wait of a disposition (design section 6.4).
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  network_rules {
    default_action             = var.firewall_default_action
    bypass                     = ["AzureServices"]
    ip_rules                   = local.firewall_admin_ip_valid ? [local.firewall_admin_ip] : []
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = {
    workload            = var.workload_name
    environment         = var.environment
    purpose             = "matter-storage"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = "restricted" # POL-DATA class: client matter documents
  }

  lifecycle {
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }
}

# ---- Per matter: key -> scope -> container -> hold.
resource "azurerm_key_vault_key" "matter" {
  #checkov:skip=CKV_AZURE_112:Software-protected key (decision D10, Standard vault); HSM-protected keys when a client contract or PCI scope requires them
  for_each = local.live_matters

  name            = "key-matter-${each.key}"
  key_vault_id    = var.key_vault_id
  key_type        = "RSA"
  key_size        = 3072
  key_opts        = ["wrapKey", "unwrapKey"]
  expiration_date = local.first_expiry

  rotation_policy {
    automatic {
      time_after_creation = local.rotate_after
    }
    expire_after         = local.expire_after
    notify_before_expiry = local.notify_before
  }

  lifecycle {
    ignore_changes = [expiration_date]
  }
}

resource "azurerm_storage_encryption_scope" "matter" {
  for_each = local.live_matters

  # Encryption scope names: letters and digits only - the matter ID
  # without hyphens (dw-2026-0001 -> matterdw20260001).
  name                               = "matter${replace(each.key, "-", "")}"
  storage_account_id                 = azurerm_storage_account.matter.id
  source                             = "Microsoft.KeyVault"
  key_vault_key_id                   = azurerm_key_vault_key.matter[each.key].versionless_id
  infrastructure_encryption_required = true
}

resource "azurerm_storage_container" "matter" {
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's blob diagnostic setting sends StorageRead to Log Analytics
  for_each = local.live_matters

  name                  = "matter-${each.key}"
  storage_account_id    = azurerm_storage_account.matter.id
  container_access_type = "private"

  # The matter's scope, and no other: no file in the container can be
  # written under another key. Set at creation only (Terraform would
  # replace the container to change it).
  default_encryption_scope          = azurerm_storage_encryption_scope.matter[each.key].name
  encryption_scope_override_enabled = false
}

# A legal hold (SOD-07: placed and released only by reviewed PR, on the
# client's written instruction approved by general counsel). While it is
# on, Azure refuses every change and deletion in the container - for the
# pipeline, the app and the owner alike; new files may still be added
# (productions). Releasing it is a PR setting legal_hold.on = false: the
# clear action below runs when its resource is removed.
resource "azapi_resource_action" "hold_set" {
  for_each = local.held_matters

  type        = "Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01"
  resource_id = "${azurerm_storage_account.matter.id}/blobServices/default/containers/${azurerm_storage_container.matter[each.key].name}"
  action      = "setLegalHold"
  method      = "POST"
  body = {
    tags                          = [each.value.legal_hold.tag]
    allowProtectedAppendWritesAll = false
  }
}

resource "azapi_resource_action" "hold_clear" {
  for_each = local.held_matters

  type        = "Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01"
  resource_id = "${azurerm_storage_account.matter.id}/blobServices/default/containers/${azurerm_storage_container.matter[each.key].name}"
  action      = "clearLegalHold"
  method      = "POST"
  when        = "destroy"
  body = {
    tags = [each.value.legal_hold.tag]
  }

  # Created after the hold, so it is removed - and clears the hold -
  # before anything else of the matter is.
  depends_on = [azapi_resource_action.hold_set]
}

# Who read, wrote or deleted which document: every read of a client
# document is evidence (design section 12), and the deletion records are
# what a destruction certificate hashes.
resource "azurerm_monitor_diagnostic_setting" "matter_blobs" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = "${azurerm_storage_account.matter.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

# CanNotDelete on the account. It also refuses deleting containers through
# Azure Resource Manager, so a disposition must lift it - pausing for the
# owner's manual verification: the second approval of every destruction.
resource "azurerm_management_lock" "matter" {
  count = var.delete_lock ? 1 : 0

  name       = "lock-${var.workload_name}-cannotdelete"
  scope      = azurerm_storage_account.matter.id
  lock_level = "CanNotDelete"
  notes      = "Client matter documents. Containers are deleted only by a disposition PR, which lifts this lock (delete_lock) behind the owner's manual verification."

  depends_on = [azurerm_monitor_diagnostic_setting.matter_blobs, azurerm_storage_container.matter]
}
