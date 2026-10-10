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
  # CanNotDelete lock on this region's evidence account (owner's rule:
  # any PR that turns it off waits for manual verification).
  storage_delete_locks = true
}

module "evidence" {
  source = "../../modules/evidence"

  workload_name              = "iaclab"
  location                   = "westus"
  location_short             = "wus"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.platform.id
  storage_delete_lock        = local.storage_delete_locks
}

output "evidence_url" {
  value = module.evidence.evidence_url
}

# ---------------------------------------------------------------------
# Pipeline agents: Managed DevOps Pool for this region (module
# terraform/modules/agent-pool; owner, 2026-10-09). Azure VMs that exist
# only while a pipeline job runs - replacing the agent on the owner's PC.
# One pool per region, so a regional outage never stops deployments.
# Idle (and free) until the pipeline is switched to it.
# ---------------------------------------------------------------------

module "agent_pool" {
  source = "../../modules/agent-pool"

  workload_name  = "iaclab"
  location       = "westus"
  location_short = "wus"
  # Dev Center isn't offered in West US: the pool uses Canada Central's
  # project (owner, 2026-10-10). A string, so planning West US never reads Canada Central.
  dev_center_project_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.DevCenter/projects/dcp-iaclab-cicd-cnc"
  log_analytics_workspace_id    = azurerm_log_analytics_workspace.platform.id
  azure_devops_organization_url = "https://dev.azure.com/ETSU-WATSOND4"
  azure_devops_projects         = ["dw-azure-iac"]
}

output "agent_pool_name" {
  value = module.agent_pool.pool_name
}

output "pipeline_identity_client_id" {
  value = module.agent_pool.pipeline_identity_client_id
}

output "pipeline_identity_principal_id" {
  value = module.agent_pool.pipeline_identity_principal_id
}
