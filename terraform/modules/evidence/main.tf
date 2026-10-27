# One copy of the compliance evidence store (roadmap C3). Each copy is
# called by its own regional root (shared/wus, shared/cnc) so a region's
# outage only affects its own copy. The pipeline uploads every snapshot
# to each copy directly: not object replication, which Microsoft
# documents as failing against an immutable destination.
#
# What a snapshot is, and why it's kept: compliance/README.md, "Evidence
# storage". Owner's decisions (2026-10-04): two copies (West US + Canada
# Central), 365-day version-level immutability (Unlocked from then,
# Locked by PR 2c, owner 2026-10-25), names as below, StorageRead +
# StorageWrite + StorageDelete logged.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}


resource "azurerm_resource_group" "evidence" {
  name     = "rg-${var.workload_name}-evidence-${var.location_short}"
  location = var.location

  tags = {
    workload            = var.workload_name
    purpose             = "compliance-evidence"
    managedBy           = "terraform"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

# The firewall's owner address (stage 08f): used only when it is an address.
locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))

  # External auditors' addresses (stage 08f PR 5, owner 2026-10-13): admitted
  # only for the length of an engagement. A Library secret that doesn't
  # exist reaches Terraform as the literal "$(AUDITOR_IP_ADDRESSES)" and
  # counts as none, so no auditor is ever admitted by accident.
  auditor_ip_none = contains(["", "none", "$(auditor_ip_addresses)"], lower(trimspace(var.auditor_ip_addresses)))
  auditor_ips     = local.auditor_ip_none ? [] : [for a in split(",", var.auditor_ip_addresses) : trimspace(a) if trimspace(a) != ""]
}

resource "azurerm_storage_account" "evidence" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall (stage 08f) to the two agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads, writes and deletes go to Log Analytics via a diagnostic setting
  name                = "st${var.workload_name}evidence${var.location_short}"
  resource_group_name = azurerm_resource_group.evidence.name
  location            = azurerm_resource_group.evidence.location

  # Terraform refuses any plan that would delete it. Azure would refuse
  # too while any snapshot is still inside its retention period. (Off for
  # one PR, #56, to replace the accounts build 120 left tainted.)
  lifecycle {
    prevent_destroy = true

    # A firewall that admits only the agent subnets would shut tier 0 and
    # every break-glass run out: no Deny without the owner's address.
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "GRS" # geo-redundant: 3 more copies in the paired region (2026-10-14), plus the separate upload to the other region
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
  # after it's written. Locked (PR 2c, owner 2026-10-25): ONE-WAY - the
  # policy can't be removed or shortened, and the account (deletable only
  # when empty) outlives its last snapshot by retention_days. Unlocked ->
  # Locked is the one change the provider makes in place; any change that
  # would replace the account is blocked by prevent_destroy. Not
  # retroactive: snapshots taken while Unlocked keep an unlocked policy.
  immutability_policy {
    state                         = "Locked"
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

  # Where requests may come from (stage 08f): the two agent subnets, the
  # owner's PC and Azure's trusted services (flow logs, diagnostics) -
  # enforced once firewall_default_action is Deny. Since showcase S-4a, also
  # the region's prod subnet-app: the review app reads public-showcase (its
  # role covers that container alone).
  network_rules {
    default_action             = var.firewall_default_action
    bypass                     = ["AzureServices"]
    ip_rules                   = distinct(concat(local.firewall_admin_ip_valid ? [local.firewall_admin_ip] : [], local.auditor_ips))
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = merge(azurerm_resource_group.evidence.tags, { data_classification = "confidential" }) # POL-DATA class (owner, 2026-10-08)
}

resource "azurerm_storage_container" "evidence" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  name                  = "compliance-evidence"
  storage_account_id    = azurerm_storage_account.evidence.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# The public showcase's files (showcase S-4a, design docs/design-showcase.md
# section 8; name approved by the owner, 2026-10-27): the public edition of
# the compliance site under site/<snapshot>/ (every deploy) and the nightly
# posture under posture/<date>-build<id>.json. A container of its own so
# the review app can be given read access to it alone - compliance-evidence
# holds the unfiltered site, with names. The account's locked immutability
# covers it too: nothing here is ever overwritten, each run adds a file.
resource "azurerm_storage_container" "showcase" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  name                  = "public-showcase"
  storage_account_id    = azurerm_storage_account.evidence.id
  container_access_type = "private" # read through Entra ID roles only, never anonymously

  lifecycle {
    prevent_destroy = true
  }
}

# Uploading snapshots and signing auditor links needs Storage Blob Data
# Contributor on the container - granted in tier 0 to the pipeline
# identities and the owner. A user-delegation link can never grant more than
# its signer holds, and links are read-only.
# Stage 08c (owner, 2026-10-10): tier-1 code no longer grants data roles to
# "whoever runs Terraform" - that was the owner while the pipeline ran as the
# owner, and would become the pipeline identity granting itself. The
# pipeline identities' roles AND the owner's existing ones are defined in
# terraform/shared/identity (tier 0). destroy = false: only Terraform's
# record is dropped here; the assignment stays in Azure, adopted by tier 0.
removed {
  from = azurerm_role_assignment.evidence_blob_contributor

  lifecycle {
    destroy = false
  }
}

# Who read, wrote or tried to delete evidence. StorageRead is the point
# here: it records every page an auditor opens, and through which signed
# link. Volume is tiny - only publishes and auditor visits touch it.
resource "azurerm_monitor_diagnostic_setting" "evidence_blobs" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.evidence.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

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

  depends_on = [azurerm_storage_container.evidence, azurerm_storage_container.showcase, azurerm_monitor_diagnostic_setting.evidence_blobs]
}
