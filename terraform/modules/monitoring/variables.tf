variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
}

variable "environment" {
  description = "Deployment environment. Drives naming and retention."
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
  description = "Resource group the workspace and flow-log storage account go in (the environment's own)."
  type        = string
}

variable "flow_log_storage_account_name" {
  description = <<-EOT
    Name of the storage account raw VNet (Virtual Network) flow logs are
    written to. Passed in rather than built from workload_name/environment
    because storage account names are globally unique across all of
    Azure, lowercase letters and digits only, max 24 characters - a
    formula that works for "dev" can silently overflow for "prod".
    Each environment states its name explicitly instead.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.flow_log_storage_account_name))
    error_message = "Storage account names must be 3-24 characters, lowercase letters and digits only."
  }
}

variable "flow_log_shared_key_access" {
  description = "Allow shared-key (account key) access to the flow-log storage account. false = identity only: Network Watcher writes with Azure's trusted-service token, Terraform reads as the identity running it (the root must set storage_use_azuread = true). Rolled out per environment, dev first (GAP-IA-SHAREDKEY-FLOWLOGS)."
  type        = bool
  default     = true
}

variable "flow_log_replication_type" {
  description = "Redundancy of the flow-log storage account: LRS (3 copies in one datacenter) or GRS (geo-redundant: 3 more copies in the region's Azure pair, e.g. East US for West US). Best practice and Azure Policy want GRS; rolled out dev first (owner, 2026-10-08) to prove the subscription's offer allows the paired region - the allowed-regions policy checks only the account's own location."
  type        = string
  default     = "LRS"

  validation {
    condition     = contains(["LRS", "GRS"], var.flow_log_replication_type)
    error_message = "flow_log_replication_type must be LRS or GRS."
  }
}

variable "flow_log_retention_days" {
  description = "How many days raw flow logs are kept in the storage account before Azure deletes them."
  type        = number
}

variable "storage_delete_lock" {
  description = "Put a CanNotDelete lock (lock-iaclab-cannotdelete) on the flow-log storage account. On for prod and prod-dr via each root's storage_delete_locks switch; off for dev and test so they stay easy to rebuild."
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Log Analytics workspace retention in days. 30 is the minimum and inside the included (free) retention window; longer costs cents per GB per month at this project's volume."
  type        = number
}

variable "log_daily_quota_gb" {
  description = <<-EOT
    Daily ingestion cap for the workspace, in GB (gigabytes) - a cost
    guard so a misconfigured resource can't flood the bill. If the cap is
    reached, ingestion stops until the next daily reset and that day's
    later logs are lost, so it's set well above normal volume.
  EOT
  type        = number
}

variable "dmz_vnet" {
  description = "The DMZ (Demilitarized Zone) VNet to enable flow logs on."
  type = object({
    id   = string
    name = string
  })
}

variable "internal_vnet" {
  description = "The internal VNet to enable flow logs on."
  type = object({
    id   = string
    name = string
  })
}

variable "nsg_ids" {
  description = "NSGs (Network Security Groups) to send rule logs to the workspace. Map key is just a label."
  type        = map(string)
}

variable "data_classification" {
  description = "Data classification tag for this module's resources (POL-DATA classes; owner, 2026-10-08): restricted (regulated data - prod and prod-dr data stores), confidential, internal (all of dev and test) or public. Audited by policy pa-iaclab-audit-data-classification."
  type        = string

  validation {
    condition     = contains(["restricted", "confidential", "internal", "public"], var.data_classification)
    error_message = "data_classification must be restricted, confidential, internal or public."
  }
}
