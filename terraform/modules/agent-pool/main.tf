# One Managed DevOps Pool: Azure DevOps pipeline agents as Azure virtual
# machines (VMs) that exist only while a pipeline job runs. Replaces the
# self-hosted agent on the owner's PC (owner, 2026-10-09: "nothing running
# when no pipeline activity is going on").
#
# Each region's shared root (shared/wus, shared/cnc) calls this once, so
# every region has its own complete pool - resource group, identity, Dev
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
  # the "selected marketplace image" format Managed DevOps Pools expects.
  # "latest": every new agent VM boots the newest patched image, so agents
  # are never older than Canonical's last release (patching for free).
  image_resource_id = "${data.azurerm_subscription.current.id}/Providers/Microsoft.Compute/Locations/${var.location}/publishers/canonical/artifacttypes/vmimage/offers/ubuntu-24_04-lts/skus/server-arm64/versions/latest"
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
resource "azurerm_dev_center" "cicd" {
  name                = "dc-${var.workload_name}-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  tags                = local.tags
}

resource "azurerm_dev_center_project" "cicd" {
  name                = "dcp-${var.workload_name}-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  dev_center_id       = azurerm_dev_center.cicd.id
  tags                = local.tags
}

resource "azurerm_managed_devops_pool" "cicd" {
  name                  = "mdp-${var.workload_name}-cicd-${var.location_short}" # also the agent pool's name in Azure DevOps
  resource_group_name   = azurerm_resource_group.cicd.name
  location              = azurerm_resource_group.cicd.location
  dev_center_project_id = azurerm_dev_center_project.cicd.id

  # One agent at a time: the organization has one free self-hosted
  # parallel job, so a second agent could never run a job anyway.
  maximum_concurrency = var.maximum_agents

  azure_devops_organization {
    organization {
      url         = var.azure_devops_organization_url
      projects    = var.azure_devops_projects # only this repository's project may use the pool
      parallelism = var.maximum_agents
    }

    # Pool administrators and users are inherited from the organization's
    # agent-pool permissions (the owner), not listed here - so no personal
    # account name lands in the repository.
    permission {
      kind = "Inherit"
    }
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

    image {
      id      = local.image_resource_id
      aliases = ["ubuntu-24.04-arm64"]
    }

    # No interactive sign-in to agent VMs: they only ever run pipeline jobs.
    security {
      interactive_logon_enabled = false
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.pipeline.id]
  }

  tags = local.tags
}

# ---------------------------------------------------------------------
# Diagnostic settings (owner's rule: every resource its own; categories
# approved 2026-10-09). All log categories each resource has; metrics off
# (project standard). The resource group, identity and Dev Center project
# have no log categories - their changes reach the Activity Log.
# ---------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "dev_center" {
  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = azurerm_dev_center.cicd.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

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

  enabled_log {
    category = "ProvisioningLogs" # each agent VM's creation and deletion, with errors (table MDPResourceLog)
  }
}
