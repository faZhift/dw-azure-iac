# West US shared infrastructure: the region's Network Watcher (used by
# dev, test and prod), the platform log workspace and the West US copy
# of the compliance evidence store. One of four
# "shared" roots - see terraform/shared/README.md. Touches only West US,
# so an outage in another region never blocks it, and it never blocks
# anything outside West US. Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azurerm" {
  features {}

  # The evidence account (module "evidence") has shared-key access
  # switched off, so anything Terraform does in its data plane (checking
  # the blob service, creating the container) must use Microsoft Entra
  # ID too - by default the provider uses the account key and fails with
  # KeyBasedAuthenticationNotPermitted (build 120). Same as
  # terraform/shared/state.
  storage_use_azuread = true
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
    workload            = "iaclab"
    purpose             = "network-watcher"
    managedBy           = "terraform-bootstrap"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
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

# ---------------------------------------------------------------------
# Platform logging: a Log Analytics workspace for things that belong to
# the whole subscription rather than to dev, test or prod - the
# subscription's Activity Log (terraform/shared/subscription) and the
# Terraform state accounts' own audit logs (terraform/shared/state). It lives here, not in an environment, so it survives any
# environment being destroyed or rebuilt (all three were, during the
# West US move).
#
# Rule for everything in this project: send AUDIT-LEVEL logs (who did
# what, deletions, security events), not exhaustive ones. Categories
# below are chosen deliberately; noisy ones are left out on purpose.
# ---------------------------------------------------------------------

resource "azurerm_resource_group" "platform" {
  name     = "rg-iaclab-platform-wus"
  location = "westus"

  tags = {
    workload            = "iaclab"
    purpose             = "platform-logging"
    managedBy           = "terraform-bootstrap"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

resource "azurerm_log_analytics_workspace" "platform" {
  name                         = "log-iaclab-platform-wus"
  resource_group_name          = azurerm_resource_group.platform.name
  location                     = azurerm_resource_group.platform.location
  sku                          = "PerGB2018"
  retention_in_days            = 365                                                                                   # audit trail incl. the Activity Log: PCI DSS 10.5.1 12 months, instantly searchable (owner, 2026-10-06); cents/month at this volume
  local_authentication_enabled = false                                                                                 # Entra ID ingestion only, like the environment workspaces (2026-10-08)
  daily_quota_gb               = 1.5                                                                                   # cost guard, same as prod's; ingestion stops for the day if reached
  tags                         = merge(azurerm_resource_group.platform.tags, { data_classification = "confidential" }) # POL-DATA class (owner, 2026-10-08)
}

# The platform workspace's own audit trail (2026-10-16): who queried it,
# from where - it holds the Activity Log and every shared resource's
# logs. Every other workspace already had one; this one didn't. To itself
# (like the environment workspaces) and to the West US write-once
# archive, where a purge of the workspace can't reach it.
resource "azurerm_monitor_diagnostic_setting" "platform_workspace" {
  name                       = "diag-to-log-iaclab-platform-wus"
  target_resource_id         = azurerm_log_analytics_workspace.platform.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id
  storage_account_id         = module.archive.storage_account_id

  enabled_log { category = "Audit" }
}

# The subscription's Activity Log: every control-plane action (create,
# change, delete, role assignment) on every resource, by whom. Azure
# keeps 90 days in the portal on its own; sending it here makes it
# queryable next to everything else. Ingesting the Activity Log into
# Log Analytics is free. Autoscale, Recommendation and ResourceHealth
# are left out as low-value noise for this project.

# ---------------------------------------------------------------------
# Moved here from the state root (2026-09-27): adopted as-is, no change
# in Azure.
# ---------------------------------------------------------------------

import {
  to = azurerm_resource_group.network_watcher_wus
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-wus"
}

import {
  to = azurerm_network_watcher.wus
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-wus/providers/Microsoft.Network/networkWatchers/NetworkWatcher_westus"
}

import {
  to = azurerm_resource_group.platform
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus"
}

import {
  to = azurerm_log_analytics_workspace.platform
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus"
}

output "platform_workspace_id" {
  value = azurerm_log_analytics_workspace.platform.id
}

# ---------------------------------------------------------------------
# Compliance evidence store, West US copy (roadmap C3; module
# terraform/modules/evidence). The pipeline uploads every deploy's
# evidence snapshot here and to the Canada Central copy; auditors get a
# time-limited read-only link (scripts/New-AuditorLink.ps1).
# ---------------------------------------------------------------------

locals {
  # Off since the burn-down (BD-B, owner 2026-10-31): a CanNotDelete lock
  # refuses deleting role assignments under it, so tier 0 could not remove
  # the destroyed pipeline identities' grants (#20261031.9, ScopeLocked).
  # The data stays protected: its write-once immutability is Locked, and
  # Azure refuses to delete the account early either way.
  storage_delete_locks = false
}

module "evidence" {
  source = "../../modules/evidence"

  archive_storage_account_id = module.archive.storage_account_id

  workload_name              = "iaclab"
  location                   = "westus"
  location_short             = "wus"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id
  storage_delete_lock        = local.storage_delete_locks

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = []                            # BD-A: no subnets - the owner's address and trusted services only
  admin_ip_address        = var.admin_ip_address
  auditor_ip_addresses    = var.auditor_ip_addresses
}

output "evidence_url" {
  value = module.evidence.evidence_url
}

# ---------------------------------------------------------------------
# Write-once archive, West US (module terraform/modules/archive; owner
# 2026-10-16). Receives this region's diagnostic logs and the state
# copies from PR 2b on; 365-day immutability, Locked since PR 2c
# (Unlocked from 2026-10-16 to 10-25).
# ---------------------------------------------------------------------

module "archive" {
  source = "../../modules/archive"

  workload_name              = "iaclab"
  location                   = "westus"
  location_short             = "wus"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id
  storage_delete_lock        = local.storage_delete_locks

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = [] # BD-A: no subnets - the owner's address and trusted services only
  admin_ip_address        = var.admin_ip_address
}

output "archive_storage_account_id" {
  value = module.archive.storage_account_id
}

# Stage 08d (owner, 2026-10-11, option A): the pipeline's runners - pool,
# identity - moved to tier 0, terraform/shared/cicd-wus,
# which runs only on the owner's PC agent: the identity that deploys must
# not be able to change who it is or where it runs. destroy = false: this
# root only forgets them; shared/cicd-wus imports the same resources, so
# nothing changes in Azure.
removed {
  from = module.agent_pool

  lifecycle {
    destroy = false
  }
}
