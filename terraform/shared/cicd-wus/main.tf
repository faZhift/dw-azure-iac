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
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No credentials block: the owner's `az login` on the PC agent (tier 0).
provider "azurerm" {
  features {}
}

# The agent image's cross-region copy (module agent-pool, stage 08e); the
# owner's `az login` too.
provider "azapi" {}

# The golden agent image version both pools run (stage 08e):
# AGENT_IMAGE_VERSION in scripts/toolchain/versions.env - the one file that
# pins the whole toolchain, so the image, the pools and the pipeline can't
# disagree.
locals {
  toolchain = { for line in split("\n", replace(file("${path.module}/../../../scripts/toolchain/versions.env"), "\r", "")) :
  split("=", line)[0] => split("=", line)[1] if can(regex("^[A-Z0-9_]+=", line)) }
}

# Who is running this root - must be the owner, never a pipeline identity.
data "azurerm_client_config" "current" {}

module "agent_pool" {
  source = "../../modules/agent-pool"

  # This region's write-once archive (shared/wus, terraform/modules/archive):
  # the runners' diagnostic settings also send there (owner, 2026-10-16).
  archive_storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-wus/providers/Microsoft.Storage/storageAccounts/stiaclabarchivewus"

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
  image_version                      = local.toolchain["AGENT_IMAGE_VERSION"]
  # One build (Canada Central, by Packer); West US copies that version, so
  # both pools run the same image. A string, not a data source: planning
  # West US never reads Canada Central.
  image_source_version_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Compute/galleries/gal_iaclab_cicd_cnc/images/img-iaclab-agent-ubuntu2404-arm64/versions/${local.toolchain["AGENT_IMAGE_VERSION"]}"

  # The agents' own network (stage 08f): clear of the environments'
  # 10.0-10.9 ranges and of 172.17.0.0/16 (used by Managed DevOps Pools).
  vnet_address_space             = "10.20.0.0/24"
  agent_subnet_prefix            = "10.20.0.0/27"
  subnet_join_role_definition_id = "00000000-0000-0000-0000-000000000004" # role-iaclab-mdp-subnet-join (terraform/shared/identity)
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
