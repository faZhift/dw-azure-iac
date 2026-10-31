# Tier 0, Canada Central: the pipeline's runners - the Managed DevOps Pool,
# its Dev Center and project (shared with West US's pool), and the pipeline
# identity id-iaclab-pipeline-cnc (module agent-pool). One of the shared
# roots - see terraform/shared/README.md.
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
# only Canada Central, and its state lives in Canada Central's home.
#
# Moved here from terraform/shared/cnc in stage 08d (import blocks below):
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

  # This region's write-once archive (shared/cnc, terraform/modules/archive):
  # the runners' diagnostic settings also send there (owner, 2026-10-16).
  archive_storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabarchivecnc"

  workload_name                      = "iaclab"
  location                           = "canadacentral"
  location_short                     = "cnc"
  log_analytics_workspace_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus" # a string, not a data source: planning Canada Central never reads West US
  azure_devops_organization_url      = "https://dev.azure.com/ETSU-WATSOND4"
  azure_devops_projects              = ["dw-azure-iac"]
  devops_infrastructure_principal_id = "00000000-0000-0000-0000-000000000010" # this tenant's DevOpsInfrastructure service principal (Managed DevOps Pools)
  image_version                      = local.toolchain["AGENT_IMAGE_VERSION"] # built here by Packer (tier-0 deploy stage), then West US copies it
  # 1.0.0 (2026-10-14): superseded by 1.0.1, and it has no West US replica,
  # so it could only ever roll back this region's pool.
  retired_image_versions = ["1.0.0"]

  # The agents' own network (stage 08f): clear of the environments'
  # 10.0-10.9 ranges and of 172.17.0.0/16 (used by Managed DevOps Pools).
  vnet_address_space             = "10.21.0.0/24"
  agent_subnet_prefix            = "10.21.0.0/27"
  subnet_join_role_definition_id = "00000000-0000-0000-0000-000000000004" # role-iaclab-mdp-subnet-join (terraform/shared/identity)
}

# Tier 0 must never run as a pipeline identity: that would let the
# deploying identity change its own runners.
check "runs_as_owner" {
  assert {
    condition     = data.azurerm_client_config.current.object_id != module.agent_pool.pipeline_identity_principal_id
    error_message = "terraform/shared/cicd-cnc is tier 0: it must run as the owner on the PC agent (local-pc), never as a pipeline identity."
  }
}

# ---- Adopted from terraform/shared/cnc's state (stage 08d). The same
# ---- resources, unchanged in Azure; shared/cnc lets go of them with a
# ---- `removed` block (destroy = false).
locals {
  rg = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc"
}

import {
  to = module.agent_pool.azurerm_resource_group.cicd
  id = local.rg
}

import {
  to = module.agent_pool.azurerm_user_assigned_identity.pipeline
  id = "${local.rg}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-pipeline-cnc"
}

import {
  to = module.agent_pool.azurerm_dev_center.cicd[0]
  id = "${local.rg}/providers/Microsoft.DevCenter/devCenters/dc-iaclab-cicd-cnc"
}

import {
  to = module.agent_pool.azurerm_dev_center_project.cicd[0]
  id = "${local.rg}/providers/Microsoft.DevCenter/projects/dcp-iaclab-cicd-cnc"
}

import {
  to = module.agent_pool.azurerm_managed_devops_pool.cicd
  id = "${local.rg}/providers/Microsoft.DevOpsInfrastructure/pools/mdp-iaclab-cicd-cnc"
}

import {
  to = module.agent_pool.azurerm_monitor_diagnostic_setting.dev_center[0]
  id = "${local.rg}/providers/Microsoft.DevCenter/devCenters/dc-iaclab-cicd-cnc|diag-to-log-iaclab-platform-wus"
}

import {
  to = module.agent_pool.azurerm_monitor_diagnostic_setting.pool
  id = "${local.rg}/providers/Microsoft.DevOpsInfrastructure/pools/mdp-iaclab-cicd-cnc|diag-to-log-iaclab-platform-wus"
}

# Burn-down BD-A (owner, 2026-10-31): the gallery's image versions 1.0.1 and
# 1.0.2 were built by Packer (the Build agent image stage), outside Terraform,
# so no plan would delete them - and Azure refuses to delete a gallery that
# still holds a version. Deleted here, while the module still exists, so
# BD-B can remove the module (pool, gallery, VNet) in one apply.
resource "azapi_resource_action" "delete_packer_image_version" {
  for_each = toset(["1.0.1", "1.0.2"])

  type        = "Microsoft.Compute/galleries/images/versions@2024-03-03"
  resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-cicd-cnc/providers/Microsoft.Compute/galleries/gal_iaclab_cicd_cnc/images/img-iaclab-agent-ubuntu2404-arm64/versions/${each.key}"
  method      = "DELETE"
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
