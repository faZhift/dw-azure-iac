# One copy of the compliance evidence store (roadmap C3). Each copy is
# called by its own regional root (shared/wus, shared/cnc) so a region's
# outage only affects its own copy. The pipeline uploads every snapshot
# to each copy directly: not object replication, which Microsoft
# documents as failing against an immutable destination.
#
# What a snapshot is, and why it's kept: compliance/README.md, "Evidence
# storage". Owner's decisions (2026-10-04): two copies (West US + Canada
# Central), 365-day version-level immutability in the Unlocked state,
# names as below, StorageRead + StorageWrite + StorageDelete logged.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "evidence" {
  name     = "rg-${var.workload_name}-evidence-${var.location_short}"
  location = var.location

  tags = {
    workload  = var.workload_name
    purpose   = "compliance-evidence"
    managedBy = "terraform"
  }
}

resource "azurerm_storage_account" "evidence" {
  name                = "st${var.workload_name}evidence${var.location_short}"
  resource_group_name = azurerm_resource_group.evidence.name
  location            = azurerm_resource_group.evidence.location

  # TEMPORARILY no prevent_destroy (build 120 recovery): the first apply
  # created both accounts but failed checking their blob service with a
  # shared key (fixed: storage_use_azuread in shared/wus and shared/cnc),
  # so Terraform marked them tainted. Replacing them needs this off; they
  # are empty (no container, no snapshots, no lock). The NEXT PR puts it
  # back:
  #   lifecycle { prevent_destroy = true }
  # Azure itself refuses to delete the account while any snapshot is
  # inside its retention period.

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "LRS" # the second copy is in another region; zone/geo redundancy would add cost, not coverage
  min_tls_version          = "TLS1_2"

  # Identity only: no shared keys (so no account-key links), no local
  # SFTP users, and the portal defaults to Entra ID. Auditor links are
  # user-delegation SAS (shared access signatures) signed with the
  # owner's identity - scripts/New-AuditorLink.ps1.
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  local_user_enabled              = false
  allow_nested_items_to_be_public = false
  # Second layer of encryption at rest (CIS Storage Services benchmark);
  # free, and only settable when the account is created.
  infrastructure_encryption_enabled = true

  # Public network access stays on: auditors open their link from their
  # own network. Every request still needs a valid signed link or an
  # Entra ID identity with a data role, and every read is logged.
  public_network_access_enabled = true

  # Version-level WORM (write once, read many) for every blob in the
  # account: a snapshot can't be changed or deleted for retention_days
  # after it's written. Unlocked = the owner can still shorten or remove
  # the policy, by PR. Locking is a one-way decision for a later PR.
  # Only settable when the account is created (changing it replaces the
  # account - which prevent_destroy blocks).
  immutability_policy {
    state                         = "Unlocked"
    period_since_creation_in_days = var.retention_days
    allow_protected_append_writes = false
  }

  blob_properties {
    versioning_enabled = true # required by version-level immutability

    # Soft delete (CIS Storage Services benchmark): a deleted container
    # or blob can be restored for 7 days. WORM already blocks deleting a
    # snapshot; this covers anything outside its retention.
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  tags = azurerm_resource_group.evidence.tags
}

resource "azurerm_storage_container" "evidence" {
  name                  = "compliance-evidence"
  storage_account_id    = azurerm_storage_account.evidence.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# Lets whoever runs Terraform (the owner; the pipeline runs as the
# owner) upload snapshots and sign auditor links. A user-delegation link
# can never grant more than its signer holds, and links are read-only.
resource "azurerm_role_assignment" "evidence_blob_contributor" {
  scope                = azurerm_storage_container.evidence.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Who read, wrote or tried to delete evidence. StorageRead is the point
# here: it records every page an auditor opens, and through which signed
# link. Volume is tiny - only publishes and auditor visits touch it.
resource "azurerm_monitor_diagnostic_setting" "evidence_blobs" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.evidence.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

# CanNotDelete lock (CIS Foundations 9.3.9). Its children can't be
# deleted while it's on; depends_on makes Terraform delete the lock
# first when the switch is turned off in the same PR. See
# terraform/shared/state/main.tf.
resource "azurerm_management_lock" "evidence" {
  count = var.storage_delete_lock ? 1 : 0

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.evidence.id
  lock_level = "CanNotDelete"
  notes      = "Compliance evidence. Lift only by PR (storage_delete_locks = false in this region's shared root)."

  depends_on = [azurerm_storage_container.evidence, azurerm_role_assignment.evidence_blob_contributor, azurerm_monitor_diagnostic_setting.evidence_blobs]
}
