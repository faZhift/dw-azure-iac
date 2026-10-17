# One Managed DevOps Pool: Azure DevOps pipeline agents as Azure virtual
# machines (VMs) that exist only while a pipeline job runs. Replaces the
# self-hosted agent on the owner's PC (owner, 2026-10-09: "nothing running
# when no pipeline activity is going on").
#
# Each region's tier-0 runner root (shared/cicd-wus, shared/cicd-cnc - run
# only on the owner's PC, stage 08d) calls this once, so every region has
# its own complete pool - resource group, identity, Dev
# Center, project, pool - and an outage in one region never stops the
# pipeline: it runs on the other region's pool.
#
# Step 1 of the move (this module): the pools exist, idle, costing nothing.
# The pipeline still runs on the PC agent until a later pull request
# switches it, after the identity has proven it can plan everything.
#
# Design decisions (owner, 2026-10-09): Ubuntu 24.04 on ARM64
# (Standard_D2ps_v5) - the subscription's default pool quota is 5 vCPUs in
# the ARM64 Dpsv5 families and 0 for every x86 family; names as below.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # The image version copied between galleries (stage 08e): azurerm's
    # shared_image_version can't take another gallery's version as source.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

data "azurerm_subscription" "current" {}

locals {
  tags = {
    workload            = var.workload_name
    purpose             = "cicd-agents"
    managedBy           = "terraform"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }

  # Canonical's Ubuntu 24.04 LTS for ARM64 from the Azure Marketplace, in
  # the "selected marketplace image" format Managed DevOps Pools expects -
  # used only while var.image_version is null (before stage 08e).
  marketplace_image_id = "${data.azurerm_subscription.current.id}/Providers/Microsoft.Compute/Locations/${var.location}/publishers/canonical/artifacttypes/vmimage/offers/ubuntu-24_04-lts/skus/server-arm64/versions/latest"

  # The golden image (stage 08e): one exact version, never "latest", so an
  # agent's software changes only through a pull request - and rolling back
  # is one too. In a copying region, the copy's ID, so the pool moves only
  # after the copy exists.
  image_resource_id = (var.image_version == null ? local.marketplace_image_id
    : var.image_source_version_id == null ? "${azurerm_shared_image.agent.id}/versions/${var.image_version}"
  : azapi_resource.image_copy[0].id)
}

resource "azurerm_resource_group" "cicd" {
  name     = "rg-${var.workload_name}-cicd-${var.location_short}"
  location = var.location
  tags     = local.tags
}

# The pipeline's own identity in this region. Attached to every agent VM in
# the pool, so pipeline steps sign in with `az login --identity` - no
# secret, no App Registration (the tenant blocks those), and no longer the
# owner's personal account. Its permissions are granted separately (next
# pull request), least privilege (owner, 2026-10-09).
resource "azurerm_user_assigned_identity" "pipeline" {
  name                = "id-${var.workload_name}-pipeline-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  tags                = local.tags
}

# Every pool belongs to a Dev Center project. Both are free grouping
# resources; nothing else (Dev Boxes, environments) is used.
#
# Dev Center isn't offered in every region - not in West US (found when
# PR #87's apply failed, 2026-10-10). Microsoft: "the dev center project
# isn't required to be in the same region or the same subscription as your
# Managed DevOps Pool". So a region without Dev Center passes an existing
# project's ID (var.dev_center_project_id) and creates none of its own
# (owner, 2026-10-10: West US uses Canada Central's project).
resource "azurerm_dev_center" "cicd" {
  count = var.dev_center_project_id == null ? 1 : 0

  name                = "dc-${var.workload_name}-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  tags                = local.tags
}

resource "azurerm_dev_center_project" "cicd" {
  count = var.dev_center_project_id == null ? 1 : 0

  name                = "dcp-${var.workload_name}-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  dev_center_id       = azurerm_dev_center.cicd[0].id
  tags                = local.tags
}

# Re-label the Canada Central Dev Center and project (created by PR #87
# before the count existed) in state - nothing is recreated.
moved {
  from = azurerm_dev_center.cicd
  to   = azurerm_dev_center.cicd[0]
}

moved {
  from = azurerm_dev_center_project.cicd
  to   = azurerm_dev_center_project.cicd[0]
}

moved {
  from = azurerm_monitor_diagnostic_setting.dev_center
  to   = azurerm_monitor_diagnostic_setting.dev_center[0]
}

# ---------------------------------------------------------------------
# The golden agent image's home in this region (stage 08e, owner
# 2026-10-12). An Azure Compute Gallery holds versioned images; the
# definition below describes the image (ARM64 Ubuntu 24.04 with the pinned
# pipeline toolchain baked in); the versions are built by Packer on the
# owner's PC - tier 0, because whoever publishes the image controls every
# agent - and the pool is pinned to one exact version.
#
# One gallery per region, so neither region's pool depends on the other
# region's gallery. Galleries and image definitions are free; each image
# version costs its storage (cents a month). Neither has log categories -
# their changes reach the Activity Log.
# ---------------------------------------------------------------------
resource "azurerm_shared_image_gallery" "cicd" {
  name                = "gal_${var.workload_name}_cicd_${var.location_short}" # galleries allow no hyphens
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  description         = "Golden images for the ${var.workload_name} pipeline agents (stage 08e). Versions are built only by the deploy pipeline's tier-0 image stage, on the owner's PC."
  tags                = local.tags
}

resource "azurerm_shared_image" "agent" {
  name                = "img-${var.workload_name}-agent-ubuntu2404-arm64"
  gallery_name        = azurerm_shared_image_gallery.cicd.name
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  description         = "Ubuntu 24.04 LTS (ARM64) with the pinned pipeline toolchain (scripts/toolchain/versions.env) - the ${var.workload_name} pipeline agents' image."

  os_type            = "Linux"
  architecture       = "Arm64" # matches var.vm_size (ARM64 Dpsv5)
  hyper_v_generation = "V2"    # Canonical's server-arm64 base is Generation 2
  specialized        = false   # generalized: Managed DevOps Pools supports only generalized images

  # Every setting below is fixed for the definition's life (changing one
  # replaces it), so they allow for later agent sizes too: accelerated
  # networking (Dpsv5 supports it), and the NVMe disk controller that v6
  # and v7 sizes require (Microsoft: DiskControllerTypes "SCSI,NVMe").
  accelerated_network_support_enabled = true
  disk_controller_type_nvme_enabled   = true

  identifier {
    publisher = var.workload_name
    offer     = "cicd-agent"
    sku       = "ubuntu-24_04-arm64"
  }

  tags = local.tags
}

# A region without its own build (West US) copies the version from the
# building region's gallery: one build, the same image in both regions, and
# each pool reads its own region's copy. Azure copies only from a replica of
# the source version in this region, so the build replicates it here
# (images/agent/agent.pkr.hcl, replication_regions). The copy is created before the old
# one is deleted (create_before_destroy), so a pool never points at a
# missing version. A version's content is fixed when it is created, so
# Azure's read-back of the body (region and ID formatting) is ignored.
resource "azapi_resource" "image_copy" {
  count = var.image_version != null && var.image_source_version_id != null ? 1 : 0

  type      = "Microsoft.Compute/galleries/images/versions@2024-03-03"
  name      = var.image_version
  parent_id = azurerm_shared_image.agent.id
  location  = azurerm_resource_group.cicd.location

  body = {
    properties = {
      storageProfile = {
        source = { id = var.image_source_version_id }
      }
      publishingProfile = {
        replicaCount       = 1
        storageAccountType = "Standard_LRS"
        excludeFromLatest  = false
      }
      safetyProfile = {
        allowDeletionOfReplicatedLocations = true
      }
    }
  }

  tags = local.tags

  timeouts {
    create = "60m"
    delete = "30m"
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [body]
  }
}

# Managed DevOps Pools reads the image through its own service principal
# (DevOpsInfrastructure); without this role, a pool using the gallery
# fails (Microsoft's configure-images guidance). Read-only: image
# definitions and versions. Tier 0 runs as the owner, who may grant it.
resource "azurerm_role_assignment" "gallery_reader" {
  scope                = azurerm_shared_image_gallery.cicd.id
  role_definition_name = "Compute Gallery Image Reader"
  principal_id         = var.devops_infrastructure_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_managed_devops_pool" "cicd" {
  name                  = "mdp-${var.workload_name}-cicd-${var.location_short}" # also the agent pool's name in Azure DevOps
  resource_group_name   = azurerm_resource_group.cicd.name
  location              = azurerm_resource_group.cicd.location
  dev_center_project_id = coalesce(var.dev_center_project_id, one(azurerm_dev_center_project.cicd[*].id))

  # One agent at a time: the organization has one free self-hosted
  # parallel job, so a second agent could never run a job anyway.
  maximum_concurrency = var.maximum_agents

  azure_devops_organization {
    organization {
      url         = var.azure_devops_organization_url
      projects    = var.azure_devops_projects # only this repository's project may use the pool
      parallelism = var.maximum_agents
    }

    # No permission block: pool administrators and users are inherited from
    # the organization's agent-pool permissions (the owner) - Azure's
    # default, so no personal account name lands in the repository. Not
    # written out as `permission { kind = "Inherit" }`: Azure doesn't return
    # the default, so the provider saw a difference on every plan and wanted
    # to replace the pool (found 2026-10-10, before the nightly drift check).
  }

  # Stateful: after a job, the agent VM waits up to grace_period for the
  # next job instead of being deleted, so one pipeline run's stages
  # (plan, gate, apply, evidence) reuse one VM - one boot and one tool
  # install per run, not per stage. Deleted after maximum_lifetime at the
  # latest, so no VM lives long enough to drift from the image. No standby
  # agents (no prediction block): zero VMs - and zero cost - while idle.
  stateful_agent {
    grace_period_time_span = var.agent_grace_period
    maximum_agent_lifetime = var.agent_maximum_lifetime
  }

  virtual_machine_scale_set_fabric {
    sku_name                     = var.vm_size
    os_disk_storage_account_type = "StandardSSD"

    # The agents run in this region's own subnet (stage 08f, network.tf),
    # so the firewalls can admit them by subnet. An in-place update: new
    # agent VMs start in the subnet, running ones finish first.
    subnet_id = azurerm_subnet.agents.id

    image {
      id      = local.image_resource_id
      aliases = ["ubuntu-24.04-arm64"]
    }

    # No interactive sign-in to agent VMs (they only ever run pipeline jobs):
    # Azure's default, so no security block - written out with `false`, Azure
    # doesn't return it and every plan showed a change (2026-10-10).
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.pipeline.id]
  }

  tags = local.tags

  # Managed DevOps Pools must be able to read the gallery before the pool
  # uses it (stage 08e), and join the subnet before the pool moves onto it
  # (stage 08f) - or the update fails. The roles were created a deploy
  # earlier, so they have taken effect; the NSG is on the subnet first.
  depends_on = [
    azurerm_role_assignment.gallery_reader,
    azurerm_role_assignment.vnet_reader,
    azurerm_role_assignment.subnet_join,
    azurerm_subnet_network_security_group_association.agents,
  ]
}

# ---------------------------------------------------------------------
# Diagnostic settings (owner's rule: every resource its own; categories
# approved 2026-10-09). All log categories each resource has; metrics off
# (project standard). The resource group, identity and Dev Center project
# have no log categories - their changes reach the Activity Log.
# ---------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "dev_center" {
  count = var.dev_center_project_id == null ? 1 : 0

  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = azurerm_dev_center.cicd[0].id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  # DataplaneAuditEvent and ResourceOperation are the audit trail; the
  # other three only ever describe Dev Boxes, which this project doesn't
  # use, so they stay empty - enabled anyway so the setting lists every
  # category (Azure Policy's diagnostic checks want all of them on).
  dynamic "enabled_log" {
    for_each = ["DataplaneAuditEvent", "ResourceOperation", "AgentHealthStatus", "ConnectionEvent", "Usage"]
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "pool" {
  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = azurerm_managed_devops_pool.cicd.id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "ProvisioningLogs" # each agent VM's creation and deletion, with errors (table MDPResourceLog)
  }
}

# Retired golden image versions (stage 08e retention, owner 2026-10-14):
# a one-shot DELETE through Azure Resource Manager, run by the deploy that
# adds the version to retired_image_versions - so a version leaves the
# gallery by pull request, never by hand. The list stays as the record;
# removing an entry later does nothing (when = "apply" only). Versions
# built by Packer are not in Terraform state, which is why this is an
# action rather than a resource being destroyed.
resource "azapi_resource_action" "retire_image_version" {
  for_each = toset(var.retired_image_versions)

  type        = "Microsoft.Compute/galleries/images/versions@2024-03-03"
  resource_id = "${azurerm_shared_image.agent.id}/versions/${each.key}"
  method      = "DELETE"

  lifecycle {
    precondition {
      condition     = each.key != var.image_version
      error_message = "retired_image_versions includes ${each.key}, the version this pool runs (image_version). Move the pool to another version first."
    }
  }
}
