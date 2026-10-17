variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
}

variable "location" {
  description = "Azure region for this pool, e.g. \"westus\"."
  type        = string
}

variable "location_short" {
  description = <<-EOT
    Short code for var.location, used in resource names ("wus" for West
    US, "cnc" for Canada Central). Stated by the calling root so names
    are predictable from its main.tf alone.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2,5}$", var.location_short))
    error_message = "location_short must be 2-5 lowercase letters."
  }
}

variable "log_analytics_workspace_id" {
  description = <<-EOT
    Resource ID of the workspace that receives the Dev Center's and the
    pool's logs (log-iaclab-platform-wus). Pass it as a string, not from a
    data source, so planning one region never reads another.
  EOT
  type        = string
}

variable "dev_center_project_id" {
  description = <<-EOT
    null (default): create this region's own Dev Center and project.
    A project's resource ID: use that project instead and create none - for
    regions where Dev Center isn't offered (West US uses Canada Central's
    dcp-iaclab-cicd-cnc; owner, 2026-10-10). Pass it as a string, not from a
    data source, so planning one region never reads another.
  EOT
  type        = string
  default     = null
}

variable "azure_devops_organization_url" {
  description = "The Azure DevOps organization the pool's agents register with, e.g. https://dev.azure.com/<org>."
  type        = string

  validation {
    condition     = can(regex("^https://dev\\.azure\\.com/[A-Za-z0-9-]+$", var.azure_devops_organization_url))
    error_message = "azure_devops_organization_url must look like https://dev.azure.com/<organization>."
  }
}

variable "azure_devops_projects" {
  description = "Azure DevOps projects allowed to use the pool. Empty would mean every project in the organization; this repository's project only is least privilege."
  type        = list(string)

  validation {
    condition     = length(var.azure_devops_projects) > 0
    error_message = "List at least one project - an empty list would open the pool to every project in the organization."
  }
}

variable "devops_infrastructure_principal_id" {
  description = <<-EOT
    Object ID of this tenant's DevOpsInfrastructure service principal (the
    Managed DevOps Pools service, app ID 31687f79-5e43-4c1e-8c63-d9f4bff5cf8b).
    It gets Compute Gallery Image Reader on the gallery so pools can use
    its images. A string, not a Microsoft Graph lookup: tier 0 needs no
    directory read for it.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.devops_infrastructure_principal_id))
    error_message = "devops_infrastructure_principal_id must be an object ID (a GUID)."
  }
}

variable "retired_image_versions" {
  description = <<-EOT
    Golden image versions to delete from THIS region's gallery (stage 08e
    retention): each is deleted once, by the deploy that adds it, and the
    list stays as the record. Never the version the pool runs (a
    precondition refuses it); only one nothing else is copied from.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for v in var.retired_image_versions : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", v))])
    error_message = "retired_image_versions entries must look like 1.0.0."
  }
}

variable "image_version" {
  description = <<-EOT
    The golden agent image version the pool runs (stage 08e) - the calling
    root reads it from scripts/toolchain/versions.env (AGENT_IMAGE_VERSION).
    null: Canonical's Ubuntu 24.04 ARM64 marketplace image ("latest"), as
    before the golden image.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.image_version == null || can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.image_version))
    error_message = "image_version must look like 1.0.0 (or be null)."
  }
}

variable "image_source_version_id" {
  description = <<-EOT
    null (default): image_version is built by Packer straight into this
    region's gallery (Canada Central). An image version's resource ID in
    another region's gallery: copy it into this region's gallery first
    (West US; one build, the same bytes in both regions). The source
    version must have a replica in this region - Azure copies only from
    one (images/agent/agent.pkr.hcl, replication_regions). A string, not a
    data source: planning one region never reads another, and the version
    may only be built later in the same deploy.
  EOT
  type        = string
  default     = null
}

variable "vm_size" {
  description = <<-EOT
    Azure VM size for each agent. Standard_D2ps_v5 = 2 vCPUs, 8 GiB,
    ARM64 (Ampere Altra), about $0.09/hour in West US - the subscription's
    default Managed DevOps Pools quota covers only the ARM64 Dpsv5 families
    (5 vCPUs each, checked 2026-10-09). Must be ARM64 to match the image.
  EOT
  type        = string
  default     = "Standard_D2ps_v5"
}

variable "maximum_agents" {
  description = "Most agent VMs at once. 1 = the organization's one free self-hosted parallel job; more agents would only wait for a job slot."
  type        = number
  default     = 1

  validation {
    condition     = var.maximum_agents >= 1 && var.maximum_agents <= 2
    error_message = "maximum_agents must be 1 or 2: the default pool quota is 5 vCPUs and each agent takes 2."
  }
}

variable "agent_grace_period" {
  description = "How long an idle agent VM waits for the next job before it is deleted (d.hh:mm:ss). Long enough to cover a run's approval gates between stages, short enough to cost little when no one approves."
  type        = string
  default     = "00:15:00"
}

variable "agent_maximum_lifetime" {
  description = "Hard limit on any one agent VM's life (d.hh:mm:ss), after which it is replaced by a fresh VM from the image."
  type        = string
  default     = "04:00:00"
}

variable "vnet_address_space" {
  description = <<-EOT
    Address space of the pool's VNet (stage 08f), e.g. "10.20.0.0/24".
    Must not overlap the environments' 10.0.0.0-10.9.255.255, nor
    172.17.0.0/16, which Managed DevOps Pools uses internally.
  EOT
  type        = string

  validation {
    condition     = can(cidrhost(var.vnet_address_space, 0)) && !startswith(var.vnet_address_space, "172.17.")
    error_message = "vnet_address_space must be a CIDR range, and not in 172.17.0.0/16 (used by Managed DevOps Pools)."
  }
}

variable "agent_subnet_prefix" {
  description = "The agents' subnet, inside vnet_address_space. Room for maximum_agents plus Azure's 5 reserved addresses; a /27 (27 usable) leaves headroom."
  type        = string

  validation {
    condition     = can(cidrhost(var.agent_subnet_prefix, 0))
    error_message = "agent_subnet_prefix must be a CIDR range."
  }
}

variable "subnet_join_role_definition_id" {
  description = <<-EOT
    The GUID of role-iaclab-mdp-subnet-join (terraform/shared/identity,
    tier 0, stage 08f), assigned to the pool service on the VNet. A string
    with a fixed value, so no plan depends on a role-definition lookup.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.subnet_join_role_definition_id))
    error_message = "subnet_join_role_definition_id must be a role definition GUID."
  }
}

variable "archive_storage_account_id" {
  description = <<-EOT
    This region's write-once archive (terraform/modules/archive): every
    diagnostic setting in this module also sends its logs there, same
    categories, unchangeable for 365 days (GAP-AU-IMMUTABLE; owner
    2026-10-16). Must be in the resources' own region - Azure Monitor
    writes nowhere else. null = Log Analytics only (dev and test: no
    audit evidence).
  EOT
  type        = string
  default     = null
}
