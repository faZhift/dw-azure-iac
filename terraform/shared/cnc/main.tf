# Canada Central shared infrastructure: the region's Network Watcher,
# used by the pre-staged Disaster Recovery copy of prod
# (environments/prod-dr), and the Canada Central copy of the compliance
# evidence store. One of four "shared" roots - see
# terraform/shared/README.md. Touches only Canada Central.
# Changed only through pull requests.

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

resource "azurerm_resource_group" "network_watcher_cnc" {
  name     = "rg-iaclab-networkwatcher-cnc"
  location = "canadacentral"

  tags = {
    workload            = "iaclab"
    purpose             = "network-watcher"
    managedBy           = "terraform-bootstrap"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

resource "azurerm_network_watcher" "cnc" {
  name                = "NetworkWatcher_canadacentral"
  resource_group_name = azurerm_resource_group.network_watcher_cnc.name
  location            = azurerm_resource_group.network_watcher_cnc.location
  tags                = azurerm_resource_group.network_watcher_cnc.tags
}

# Moved here from the state root (2026-09-27): adopted as-is.
import {
  to = azurerm_resource_group.network_watcher_cnc
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-cnc"
}

import {
  to = azurerm_network_watcher.cnc
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-cnc/providers/Microsoft.Network/networkWatchers/NetworkWatcher_canadacentral"
}

# ---------------------------------------------------------------------
# Compliance evidence store, Canada Central copy (roadmap C3; module
# terraform/modules/evidence). The pipeline uploads every deploy's
# evidence snapshot here and to the West US copy; auditors get a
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
  location                   = "canadacentral"
  location_short             = "cnc"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus" # a string, not a data source: planning Canada Central never reads West US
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

  workload_name                 = "iaclab"
  location                      = "canadacentral"
  location_short                = "cnc"
  log_analytics_workspace_id    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus" # a string, not a data source: planning Canada Central never reads West US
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
