# Tier 0, West US: the pipeline's runners - the Managed DevOps Pool and the
# pipeline identity id-iaclab-pipeline-wus (module agent-pool). One of the
# shared roots - see terraform/shared/README.md.
#
# Why tier 0 (owner, 2026-10-11, stage 08d option A): the identity that
# deploys must not be able to change who it is or where it runs. The
# pipeline identities' role (role-iaclab-pipeline-deployer, in
# terraform/shared/identity) excludes writing managed identities, their
# federated credentials, pools and Dev Centers - a hijacked pipeline run
# could otherwise plant a backdoor sign-in for itself. So this root, like
# shared/identity, runs only on the owner's PC agent, signed in as the owner.
#
# Its own root per region (not in shared/identity): shared/identity reads no
# region, so no outage ever blocks a permissions change; this root reads
# only West US (the Dev Center project it uses is in Canada Central, but is
# passed as an ID string, never read), and its state lives in West US's home.
#
# Moved here from terraform/shared/wus in stage 08d (import blocks below):
# nothing changes in Azure. Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# No credentials block: the owner's `az login` on the PC agent (tier 0).
provider "azurerm" {
  features {}
}

# Who is running this root - must be the owner, never a pipeline identity.
data "azurerm_client_config" "current" {}

module "agent_pool" {
  source = "../../modules/agent-pool"

  workload_name  = "iaclab"
  location       = "westus"
  location_short = "wus"
  # Dev Center isn't offered in West US: the pool uses Canada Central's
  # project (owner, 2026-10-10). A string, so planning West US never reads Canada Central.
  dev_center_project_id              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.DevCenter/projects/dcp-iaclab-cicd-cnc"
  log_analytics_workspace_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus"
  azure_devops_organization_url      = "https://dev.azure.com/ETSU-WATSOND4"
  azure_devops_projects              = ["dw-azure-iac"]
  devops_infrastructure_principal_id = "00000000-0000-0000-0000-000000000010" # this tenant's DevOpsInfrastructure service principal (Managed DevOps Pools)
}

# Tier 0 must never run as a pipeline identity: that would let the
# deploying identity change its own runners.
check "runs_as_owner" {
  assert {
    condition     = data.azurerm_client_config.current.object_id != module.agent_pool.pipeline_identity_principal_id
    error_message = "terraform/shared/cicd-wus is tier 0: it must run as the owner on the PC agent (local-pc), never as a pipeline identity."
  }
}

# ---- Adopted from terraform/shared/wus's state (stage 08d). The same
# ---- resources, unchanged in Azure; shared/wus lets go of them with a
# ---- `removed` block (destroy = false).
locals {
  rg = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-wus"
}

import {
  to = module.agent_pool.azurerm_resource_group.cicd
  id = local.rg
}

import {
  to = module.agent_pool.azurerm_user_assigned_identity.pipeline
  id = "${local.rg}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-pipeline-wus"
}

import {
  to = module.agent_pool.azurerm_managed_devops_pool.cicd
  id = "${local.rg}/providers/Microsoft.DevOpsInfrastructure/pools/mdp-iaclab-cicd-wus"
}

import {
  to = module.agent_pool.azurerm_monitor_diagnostic_setting.pool
  id = "${local.rg}/providers/Microsoft.DevOpsInfrastructure/pools/mdp-iaclab-cicd-wus|diag-to-log-iaclab-platform-wus"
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
