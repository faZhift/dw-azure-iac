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
  description = "Azure region for everything this module creates."
  type        = string
  default     = "northcentralus"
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

variable "flow_log_retention_days" {
  description = "How many days raw flow logs are kept in the storage account before Azure deletes them."
  type        = number
}

variable "log_retention_days" {
  description = "Log Analytics workspace retention. 30 is the minimum, and inside the free retention window."
  type        = number
  default     = 30
}

variable "network_watcher_name" {
  description = <<-EOT
    The region's Network Watcher. Azure creates exactly one per region per
    subscription automatically, the first time a VNet is created there.
    It's shared by dev/test/prod, so this module references it and never
    owns it - see README.md.
  EOT
  type        = string
  default     = "NetworkWatcher_northcentralus"
}

variable "network_watcher_resource_group_name" {
  description = "Resource group Azure put the Network Watcher in (also where flow log resources live)."
  type        = string
  default     = "NetworkWatcherRG"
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
