# Local state, by design — see README.md in this folder.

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
    workload  = "iaclab"
    purpose   = "terraform-remote-state"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_storage_account" "state" {
  name                = "stiaclabtfstate${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location

  account_tier             = "Standard"
  account_replication_type = "LRS" # local-only redundancy is fine for a lab's state file
  min_tls_version          = "TLS1_2"

  # No shared-key access: every request must carry a Microsoft Entra ID
  # identity, so every state read/write is attributable to someone (stage
  # 04d). Rollback, if ever needed, doesn't require a key:
  #   az storage account update -n <name> --allow-shared-key-access true
  shared_access_key_enabled = false

  # Blob versioning means an accidental `terraform apply` that corrupts
  # state isn't unrecoverable — previous blob versions are still there.
  # Change feed (a log of every blob change) is what object replication
  # reads to know what to copy to the West US / Canada Central replicas.
  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true
  }

  tags = azurerm_resource_group.state.tags
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# ---------------------------------------------------------------------
# State replicas: read-only copies of the state container in two more
# regions, so losing North Central US never means losing Terraform state.
#
# Azure's built-in geo-redundant storage (GRS) can only copy to a
# region's official pair - South Central US for North Central US, which
# this subscription's allowed-regions policy blocks. Object replication
# can target any region, up to two destinations per source account.
#
# Each replica has its own resource group IN ITS OWN REGION: a resource
# group's region holds the metadata for everything in it, and if that
# region is down, nothing in the group can be changed - even resources
# physically elsewhere. A West US replica managed from a North Central US
# group would be frozen during exactly the outage it exists for.
#
# Replicas are read-only while replication is active. To use one in an
# outage: delete its replication policy (makes it writable), then point
# the pipeline's TFSTATE_RG / TFSTATE_SA variables at it. See README.md.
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
    workload  = "iaclab"
    purpose   = "terraform-remote-state-replica"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_storage_account" "state_replica" {
  for_each = local.state_replicas

  name                = "stiaclabtfstate${each.key}"
  resource_group_name = azurerm_resource_group.state_replica[each.key].name
  location            = each.value

  account_tier                    = "Standard"
  account_replication_type        = "LRS" # redundancy comes from having three regions, not from each copy
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # same as the primary - identity-only access
  allow_nested_items_to_be_public = false

  # Required on every destination of an object replication policy.
  blob_properties {
    versioning_enabled = true
  }

  tags = azurerm_resource_group.state_replica[each.key].tags
}

resource "azurerm_storage_container" "tfstate_replica" {
  for_each = local.state_replicas

  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state_replica[each.key].id
  container_access_type = "private"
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

data "azurerm_client_config" "current" {}

resource "azurerm_role_assignment" "state_blob_contributor" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_role_assignment" "state_replica_blob_contributor" {
  for_each = local.state_replicas

  scope                = azurerm_storage_container.tfstate_replica[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# ---------------------------------------------------------------------
# Network Watcher for West US. Azure only auto-creates one per region
# AFTER the first VNet there exists, but the environments' monitoring
# module looks it up at plan time - so it has to exist first. Azure's own
# naming convention (NetworkWatcher_<region>) so Azure recognizes it and
# never creates a duplicate; its own West US resource group for the same
# region-metadata reason as the state replicas above. Shared by dev,
# test and prod, so it lives here rather than in any one environment.
# ---------------------------------------------------------------------

resource "azurerm_resource_group" "network_watcher_wus" {
  name     = "rg-iaclab-networkwatcher-wus"
  location = "westus"

  tags = {
    workload  = "iaclab"
    purpose   = "network-watcher"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_network_watcher" "wus" {
  name                = "NetworkWatcher_westus"
  resource_group_name = azurerm_resource_group.network_watcher_wus.name
  location            = azurerm_resource_group.network_watcher_wus.location
  tags                = azurerm_resource_group.network_watcher_wus.tags
}

# Canada Central, the Disaster Recovery (DR) region (stage 06): the
# pre-staged prod copy there (terraform/environments/prod-dr) has flow
# logs too, so it needs this region's watcher for the same reason. Free.
resource "azurerm_resource_group" "network_watcher_cnc" {
  name     = "rg-iaclab-networkwatcher-cnc"
  location = "canadacentral"

  tags = {
    workload  = "iaclab"
    purpose   = "network-watcher"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_network_watcher" "cnc" {
  name                = "NetworkWatcher_canadacentral"
  resource_group_name = azurerm_resource_group.network_watcher_cnc.name
  location            = azurerm_resource_group.network_watcher_cnc.location
  tags                = azurerm_resource_group.network_watcher_cnc.tags
}

# ---------------------------------------------------------------------
# Platform logging: a Log Analytics workspace for things that belong to
# the whole subscription rather than to dev, test or prod - the
# subscription's Activity Log, and the Terraform state accounts' own
# audit logs. It lives here, not in an environment, so it survives any
# environment being destroyed or rebuilt (all three were, during the
# West US move).
#
# Rule for everything in this project: send AUDIT-LEVEL logs (who did
# what, deletions, security events), not exhaustive ones. Categories
# below are chosen deliberately; noisy ones are left out on purpose.
# ---------------------------------------------------------------------

data "azurerm_subscription" "current" {}

resource "azurerm_resource_group" "platform" {
  name     = "rg-iaclab-platform-wus"
  location = "westus"

  tags = {
    workload  = "iaclab"
    purpose   = "platform-logging"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_log_analytics_workspace" "platform" {
  name                = "log-iaclab-platform-wus"
  resource_group_name = azurerm_resource_group.platform.name
  location            = azurerm_resource_group.platform.location
  sku                 = "PerGB2018"
  retention_in_days   = 90  # audit trail: longer than the 30-day included window, costs cents at this volume
  daily_quota_gb      = 1.5 # cost guard, same as prod's; ingestion stops for the day if reached
  tags                = azurerm_resource_group.platform.tags
}

# The subscription's Activity Log: every control-plane action (create,
# change, delete, role assignment) on every resource, by whom. Azure
# keeps 90 days in the portal on its own; sending it here makes it
# queryable next to everything else. Ingesting the Activity Log into
# Log Analytics is free. Autoscale, Recommendation and ResourceHealth
# are left out as low-value noise for this project.
resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-log-to-log-iaclab-platform-wus"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id

  enabled_log { category = "Administrative" } # create/update/delete of resources, role assignments
  enabled_log { category = "Security" }       # Microsoft Defender for Cloud alerts
  enabled_log { category = "Policy" }         # Azure Policy decisions - e.g. the allowed-regions policy denying something
  enabled_log { category = "ServiceHealth" }  # Azure incidents affecting this subscription
  enabled_log { category = "Alert" }          # Azure Monitor alerts firing
}

# Who wrote or deleted Terraform state. Reads are left out - the
# pipeline reads state constantly, which would be noise.
resource "azurerm_monitor_diagnostic_setting" "state_blobs" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.state.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id

  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

# Replicas: only deletes. Writes there are object replication doing its
# job; a delete would mean someone tampering with a backup copy.
resource "azurerm_monitor_diagnostic_setting" "state_replica_blobs" {
  for_each = local.state_replicas

  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = "${azurerm_storage_account.state_replica[each.key].id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id

  enabled_log { category = "StorageDelete" }
}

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
