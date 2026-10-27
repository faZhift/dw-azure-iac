variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string

  validation {
    condition     = length(var.workload_name) >= 3 && length(var.workload_name) <= 10
    error_message = "workload_name must be 3-10 characters."
  }
}

variable "environment" {
  description = "Deployment environment. Drives naming."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "location" {
  description = "Azure region for everything this module creates, e.g. \"westus\"."
  type        = string
}

variable "location_short" {
  description = <<-EOT
    Short code for var.location, used in resource names (e.g. "wus" for
    West US, "cnc" for Canada Central). A variable rather than a lookup
    table so each environment states it explicitly and names are
    predictable from the environment's main.tf alone.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2,5}$", var.location_short))
    error_message = "location_short must be 2-5 lowercase letters."
  }
}

variable "resource_group_name" {
  description = "Existing resource group to deploy into (this module does not create one)."
  type        = string
}

variable "dmz_vnet_cidr" {
  description = "Address space for the DMZ (Demilitarized Zone) VNet."
  type        = string
}

variable "dmz_subnet_cidr" {
  description = "Address prefix for the DMZ subnet."
  type        = string
}

variable "internal_vnet_cidr" {
  description = "Address space for the internal VNet (holds App and Data subnets)."
  type        = string
}

variable "app_subnet_cidr" {
  description = "Address prefix for the App subnet, inside the internal VNet."
  type        = string
}

variable "data_subnet_cidr" {
  description = "Address prefix for the Data subnet, inside the internal VNet."
  type        = string
}

variable "app_port" {
  description = "Port the App tier listens on. DMZ may reach App only on this port."
  type        = number
  default     = 8443
}

variable "db_port" {
  description = "Port the Data tier listens on (1433, SQL Server / Azure SQL). App may reach Data only on this port."
  type        = number
  default     = 1433
}

variable "app_service_integration" {
  description = <<-EOT
    Stage 07: prepare subnet-app for App Service virtual network
    integration - delegated to Microsoft.Web/serverFarms (an integrated
    app's outbound traffic then leaves from this subnet) and given the
    cross-region storage service endpoint (Microsoft.Storage.Global), so
    the matter account's firewall can admit the subnet from either region.
    true in prod and prod-dr only: test's app runs without integration.
  EOT
  type        = bool
  default     = false
}

variable "app_storage_outbound" {
  description = <<-EOT
    Stage 07: one outbound NSG rule from subnet-app to Azure Storage on 443,
    the integrated app's only other outbound need besides the database:
    { name, service_tag }. prod: AllowStorageOutbound to Storage.WestUS (the
    matter account); prod-dr: AllowStorageSecondaryOutbound to
    Storage.EastUS (that account's read-only secondary, West US's pair).
    null: no rule.
  EOT
  type = object({
    name        = string
    service_tag = string
  })
  default = null
}

variable "app_evidence_outbound" {
  description = <<-EOT
    Showcase S-4a (owner, 2026-10-27): a second outbound NSG rule from
    subnet-app to Azure Storage on 443, for the review app's read of its
    region's public-showcase container when that evidence account sits in a
    region app_storage_outbound doesn't cover: { name, service_tag }.
    prod-dr: AllowEvidenceStorageOutbound to Storage.CanadaCentral
    (stiaclabevidencecnc). Prod needs none: Storage.WestUS already covers
    stiaclabevidencewus. null: no rule.
  EOT
  type = object({
    name        = string
    service_tag = string
  })
  default = null
}
