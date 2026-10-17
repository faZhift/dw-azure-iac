# Terraform state storage: the primary account (North Central US), its
# replicas (West US, Canada Central) and the replication between them.
# One of four "shared" roots - see terraform/shared/README.md. Changed
# ONLY through pull requests; the pipeline plans it when this folder
# changes and applies it after approval.
#
# The one root that spans all three regions - replication is
# cross-region by nature - so it can only be planned while all three are
# reachable. Nothing else waits on it.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# No explicit credentials block: the azurerm provider falls back to
# whatever `az` is currently logged in as. That's the whole point — see
# the CI/CD auth explanation in docs/01-cicd-setup.md.
provider "azurerm" {
  features {}

  # The state accounts below have shared-key access switched off, so
  # anything Terraform does inside them (their blob/container data plane)
  # must use Microsoft Entra ID too - by default the provider would use
  # the account key and fail. See "State access by identity" below.
  storage_use_azuread = true
}

# Storage account names must be globally unique across all of Azure, so a
# fixed name would eventually collide with someone else's. This makes it
# unique without you having to pick a number.
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "azurerm_resource_group" "state" {
  name     = "rg-iaclab-tfstate"
  location = "northcentralus"

  tags = {
    workload            = "iaclab"
    purpose             = "terraform-remote-state"
    managedBy           = "terraform-bootstrap"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

resource "azurerm_storage_account" "state" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall (stage 08f) to the two agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads, writes and deletes go to Log Analytics via a diagnostic setting
  name                = "stiaclabtfstate${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location

  # Every environment's state - including this config's own - lives here.
  # Terraform refuses any plan that would delete it.
  lifecycle {
    prevent_destroy = true

    # A firewall that admits only the subnets would shut tier 0 out of its
    # own state (network.tf): no Deny without a valid owner address.
    precondition {
      condition     = local.state_firewall_default_action.primary == "Allow" || local.admin_ip_valid
      error_message = "The state accounts' firewall denies by default but ADMIN_IP_ADDRESS (vg-iaclab-contacts) is not a valid IPv4 address: tier 0 and every break-glass run would be shut out of the state."
    }
  }

  account_tier             = "Standard"
  account_replication_type = "GRS" # geo-redundant: 3 more copies in the paired region (2026-10-14)
  min_tls_version          = "TLS1_2"

  # No shared-key access: every request must carry a Microsoft Entra ID
  # identity, so every state read/write is attributable to someone (stage
  # 04d). Rollback, if ever needed, doesn't require a key:
  #   az storage account update -n <name> --allow-shared-key-access true
  shared_access_key_enabled = false

  # No container can ever be made public (anonymous read) - the replicas
  # already said so; the primary didn't (Checkov CKV_AZURE_190, 2026-10-06).
  allow_nested_items_to_be_public = false

  # Blob versioning means an accidental `terraform apply` that corrupts
  # state isn't unrecoverable — previous blob versions are still there.
  # Change feed (a log of every blob change) is what object replication
  # reads to know what to copy to the West US / Canada Central replicas.
  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true

    # Soft delete (Checkov CKV2_AZURE_38, 2026-10-06): a deleted state blob
    # or a whole deleted container can be restored for 7 days. The delete
    # lock protects the account, not what's inside it.
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  # Where requests may come from (stage 08f) - see network.tf.
  network_rules {
    default_action             = local.state_firewall_default_action.primary
    bypass                     = ["AzureServices"]
    ip_rules                   = local.admin_ip_valid ? [local.admin_ip] : []
    virtual_network_subnet_ids = local.agent_subnet_ids
  }

  tags = merge(azurerm_resource_group.state.tags, { data_classification = "confidential" }) # POL-DATA class (owner, 2026-10-08)
}

resource "azurerm_storage_container" "tfstate" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# ---------------------------------------------------------------------
# State replicas: read-only copies of the state container in two more
# regions, so losing North Central US never means losing Terraform state.
#
# Two layers of redundancy (owner, 2026-10-09; GRS applied 2026-10-14):
#   - every state account is also geo-redundant (GRS): Azure keeps three
#     more copies in the region's official pair (South Central US for
#     North Central US, East US for West US, Canada East for Canada
#     Central). The allowed-regions policy checks only an account's own
#     location, so the pair is allowed - proven in dev first.
#   - object replication (below) keeps a live, read-only copy in our own
#     other two regions. GRS alone would not do: reaching a GRS copy
#     needs a customer-initiated failover that takes hours, while a
#     replica is usable at once. Object replication can target any
#     region, up to two destinations per source account.
#
# Each replica has its own resource group IN ITS OWN REGION: a resource
# group's region holds the metadata for everything in it, and if that
# region is down, nothing in the group can be changed - even resources
# physically elsewhere. A West US replica managed from a North Central US
# group would be frozen during exactly the outage it exists for.
#
# Replicas are read-only while replication is active. Only if a region is
# lost for good: delete the lost account's policy on a surviving replica
# (makes it writable) and point that chain at it - see
# docs/02-break-glass.md. A plain outage needs none of this.
# ---------------------------------------------------------------------

locals {
  state_replicas = {
    wus = "westus"
    cnc = "canadacentral"
  }
}

resource "azurerm_resource_group" "state_replica" {
  for_each = local.state_replicas

  name     = "rg-iaclab-tfstate-${each.key}"
  location = each.value

  tags = {
    workload            = "iaclab"
    purpose             = "terraform-remote-state-replica"
    managedBy           = "terraform-bootstrap"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

resource "azurerm_storage_account" "state_replica" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_59:Public endpoint stays on, restricted by the firewall (stage 08f) to the two agent subnets, the owner's PC and trusted Azure services; access is Entra ID only
  #checkov:skip=CKV2_AZURE_33:No private endpoint (about $7.30/month each): the firewall admits the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; customer-managed keys add key operations with no benefit here
  #checkov:skip=CKV_AZURE_33:No queues are used; blob reads, writes and deletes go to Log Analytics via a diagnostic setting
  for_each = local.state_replicas

  name                = "stiaclabtfstate${each.key}"
  resource_group_name = azurerm_resource_group.state_replica[each.key].name
  location            = each.value

  lifecycle {
    prevent_destroy = true # the state backups

    # A firewall that admits only the subnets would shut tier 0 out of its
    # own state (network.tf): no Deny without a valid owner address.
    precondition {
      condition     = local.state_firewall_default_action[each.key] == "Allow" || local.admin_ip_valid
      error_message = "The state accounts' firewall denies by default but ADMIN_IP_ADDRESS (vg-iaclab-contacts) is not a valid IPv4 address: tier 0 and every break-glass run would be shut out of the state."
    }
  }

  account_tier                    = "Standard"
  account_replication_type        = "GRS" # geo-redundant: 3 more copies in the paired region (2026-10-14)
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # same as the primary - identity-only access
  allow_nested_items_to_be_public = false

  # Versioning: required on every destination of an object replication
  # policy. Change feed: required on every source - each replica account
  # is also the HOME of one chain's state (tfstate-wus / tfstate-cnc),
  # which it replicates to the other two accounts.
  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true

    # Soft delete, as on the primary.
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  # Where requests may come from (stage 08f) - see network.tf.
  network_rules {
    default_action             = local.state_firewall_default_action[each.key]
    bypass                     = ["AzureServices"]
    ip_rules                   = local.admin_ip_valid ? [local.admin_ip] : []
    virtual_network_subnet_ids = local.agent_subnet_ids
  }

  tags = merge(azurerm_resource_group.state_replica[each.key].tags, { data_classification = "confidential" }) # POL-DATA class (owner, 2026-10-08)
}

resource "azurerm_storage_container" "tfstate_replica" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  for_each = local.state_replicas

  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state_replica[each.key].id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_object_replication" "state" {
  for_each = local.state_replicas

  source_storage_account_id      = azurerm_storage_account.state.id
  destination_storage_account_id = azurerm_storage_account.state_replica[each.key].id

  rules {
    source_container_name      = azurerm_storage_container.tfstate.name
    destination_container_name = azurerm_storage_container.tfstate_replica[each.key].name
    copy_blobs_created_after   = "Everything" # include the state files that already exist, not just new writes
  }
}

# ---------------------------------------------------------------------
# State follows its failure domain (owner's decision, 2026-09-30): each
# regional chain keeps its state IN ITS OWN REGION, so an outage can only
# block Terraform for resources that are down anyway.
#   tfstate     - home North Central US: the region-less roots
#                 (shared/state, subscription, sqlalias)
#   tfstate-wus - home West US: shared/wus, dev, test, prod
#   tfstate-cnc - home Canada Central: shared/cnc, prod-dr
# Every account holds all three containers - its own home plus read-only
# replicas of the other two - so each chain's state also survives the
# loss of its home region. Object replication allows each account two
# outgoing and two incoming policies: exactly what three regions need.
# ---------------------------------------------------------------------

locals {
  state_account_ids = {
    ncus = azurerm_storage_account.state.id
    wus  = azurerm_storage_account.state_replica["wus"].id
    cnc  = azurerm_storage_account.state_replica["cnc"].id
  }

  # Every (chain, account) pair: tfstate-<chain> in each account.
  chain_containers = {
    for pair in setproduct(keys(local.state_replicas), keys(local.state_account_ids)) :
    "${pair[0]}-in-${pair[1]}" => { chain = pair[0], account = pair[1] }
  }

  # Each chain's home replicates to the two other accounts.
  chain_replication = {
    for pair in setproduct(keys(local.state_replicas), keys(local.state_account_ids)) :
    "${pair[0]}-to-${pair[1]}" => { chain = pair[0], destination = pair[1] }
    if pair[0] != pair[1]
  }
}

resource "azurerm_storage_container" "chain" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV2_AZURE_21:Blob read logging is on: the account's diagnostic setting sends StorageRead to Log Analytics
  for_each = local.chain_containers

  name                  = "tfstate-${each.value.chain}"
  storage_account_id    = local.state_account_ids[each.value.account]
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_object_replication" "chain" {
  for_each = local.chain_replication

  source_storage_account_id      = local.state_account_ids[each.value.chain]
  destination_storage_account_id = local.state_account_ids[each.value.destination]

  rules {
    source_container_name      = azurerm_storage_container.chain["${each.value.chain}-in-${each.value.chain}"].name
    destination_container_name = azurerm_storage_container.chain["${each.value.chain}-in-${each.value.destination}"].name
    copy_blobs_created_after   = "Everything"
  }
}

# ---------------------------------------------------------------------
# State access by identity (stage 04d). Terraform's backends read and
# write state with Microsoft Entra ID (`use_azuread_auth = true`) instead
# of the storage account's shared key, so every state write is logged
# with WHO made it, not just the IP address it came from.
#
# Being subscription Owner covers managing the storage accounts (the
# control plane) but not reading or writing blob data (the data plane),
# so the identity running Terraform - you, locally, or the pipeline,
# which runs as you - needs this data role. Scoped to the `tfstate`
# container only (least privilege, as HashiCorp recommends). Granted on
# the replicas too, so the outage procedure (make a replica writable,
# point the pipeline at it) works without an extra permission step.
# Role assignment names are GUIDs Azure requires; Terraform generates
# them.
# ---------------------------------------------------------------------

# Stage 08c (owner, 2026-10-10): tier-1 code no longer grants data roles to
# "whoever runs Terraform" - that was the owner while the pipeline ran as the
# owner, and would become the pipeline identity granting itself. The
# pipeline identities' roles AND the owner's existing ones are defined in
# terraform/shared/identity (tier 0). destroy = false: only Terraform's
# record is dropped here; the assignment stays in Azure, adopted by tier 0.
removed {
  from = azurerm_role_assignment.state_blob_contributor

  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_role_assignment.state_replica_blob_contributor

  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_role_assignment.chain_blob_contributor

  lifecycle {
    destroy = false
  }
}

# ---------------------------------------------------------------------
# Delete locks (CIS Foundations 9.3.9). prevent_destroy only stops
# Terraform; an Azure Resource Manager CanNotDelete lock also stops the
# portal, the CLI and any other tool from deleting a state account. Reads,
# writes and setting changes still work.
#
# A lock also applies to the account's children - its replication
# policy, role assignments and diagnostic settings can't be deleted
# while it's on. When a change must delete one of those (or the account
# itself), lift the locks by PR - in the same PR as the change, or before:
#   storage_delete_locks = false  -> apply removes the locks first
#   (the replacement / DR change)
#   storage_delete_locks = true   -> a later PR puts them back
# Any PR that removes a lock pauses for the owner's manual verification
# (azure-pipelines.yml). ReadOnly locks (CIS 9.3.10) were considered and
# rejected: they block the setting updates Terraform itself makes.
#
# A region lost for good: this root may not be able to run (its own state
# is in North Central US), so the break-glass procedure removes a
# surviving replica's lock by CLI before it deletes the lost account's
# replication policy (docs/02-break-glass.md).
# ---------------------------------------------------------------------

locals {
  storage_delete_locks = true
}

resource "azurerm_management_lock" "state" {
  count = local.storage_delete_locks ? 1 : 0

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.state.id
  lock_level = "CanNotDelete"
  notes      = "Terraform state. Lift only by PR (storage_delete_locks = false in terraform/shared/state)."

  # Destroy order: Terraform deletes a resource before what it depends on,
  # so with these the lock goes first and the lift and the change can be
  # one PR.
  depends_on = [azurerm_storage_object_replication.state, azurerm_storage_object_replication.chain, azurerm_storage_container.chain,
  azurerm_monitor_diagnostic_setting.state_blobs]
}

resource "azurerm_management_lock" "state_replica" {
  for_each = local.storage_delete_locks ? local.state_replicas : {}

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_storage_account.state_replica[each.key].id
  lock_level = "CanNotDelete"
  notes      = "Terraform state replica. Lift only by PR, or by the break-glass procedure (docs/02-break-glass.md)."

  depends_on = [azurerm_storage_object_replication.state, azurerm_storage_object_replication.chain, azurerm_storage_container.chain,
  azurerm_monitor_diagnostic_setting.state_replica_blobs]
}

# ---------------------------------------------------------------------
# Audit logs of the state accounts, sent to the platform workspace
# (log-iaclab-platform-wus, managed in terraform/shared/wus). Referenced
# by its ID as a plain string, not a data source, so this root never
# reads the workspace just to plan.
# ---------------------------------------------------------------------

locals {
  platform_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus"
}

resource "azurerm_monitor_diagnostic_setting" "state_blobs" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.state.id}/blobServices/default"
  log_analytics_workspace_id = local.platform_workspace_id
  storage_account_id         = module.archive.storage_account_id # North Central US write-once archive (owner, 2026-10-16)

  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

# The West US and Canada Central accounts: writes and deletes. Each is
# the home of one chain's state, so every state write there must be
# attributable, like on the primary (owner-approved 2026-09-30).
# Replication's own copies into the replica containers are logged too -
# a few per pipeline run.
resource "azurerm_monitor_diagnostic_setting" "state_replica_blobs" {
  for_each = local.state_replicas

  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.state_replica[each.key].id}/blobServices/default"
  log_analytics_workspace_id = local.platform_workspace_id
  # The replica's own region's write-once archive (shared/wus, shared/cnc):
  # Azure Monitor writes only within a resource's region.
  storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-${each.key}/providers/Microsoft.Storage/storageAccounts/stiaclabarchive${each.key}"

  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

# ---------------------------------------------------------------------
# Moved out of this root (2026-09-27) so that one region being down can't
# block changes anywhere else. `removed` with destroy = false makes
# Terraform FORGET these here without touching them in Azure; the new
# roots import them. See terraform/shared/README.md.
# ---------------------------------------------------------------------

removed {
  from = azurerm_resource_group.network_watcher_wus # now terraform/shared/wus
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_network_watcher.wus # now terraform/shared/wus
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_resource_group.platform # now terraform/shared/wus
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_log_analytics_workspace.platform # now terraform/shared/wus
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_resource_group.network_watcher_cnc # now terraform/shared/cnc
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_network_watcher.cnc # now terraform/shared/cnc
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_monitor_diagnostic_setting.activity_log # now terraform/shared/subscription
  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_consumption_budget_subscription.monthly # now terraform/shared/subscription
  lifecycle {
    destroy = false
  }
}

# dw-admin-rg, dw-claude-mi and its Reader role were imported here in
# PR #25 so they could be deleted through Terraform (the user's request,
# 2026-09-27). Their blocks are gone now, so this apply DELETES them.

output "resource_group_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment."
  value       = azurerm_resource_group.state.name
}

output "storage_account_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment, and set it as the TFSTATE_SA pipeline variable."
  value       = azurerm_storage_account.state.name
}

output "container_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment."
  value       = azurerm_storage_container.tfstate.name
}

# ---------------------------------------------------------------------
# Write-once archive, North Central US (module terraform/modules/archive;
# owner 2026-10-16). This root owns the region: Azure Monitor sends the
# state primary's logs only to an archive in its own region, and the
# region-less roots' state copies land here too (from PR 2b on).
# 365-day immutability, Unlocked until a later PR locks it.
# ---------------------------------------------------------------------

module "archive" {
  source = "../../modules/archive"

  workload_name              = "iaclab"
  location                   = "northcentralus"
  location_short             = "ncus"
  log_analytics_workspace_id = local.platform_workspace_id
  storage_delete_lock        = local.storage_delete_locks

  firewall_default_action = local.state_firewall_default_action.primary
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

output "archive_storage_account_id" {
  value = module.archive.storage_account_id
}
