variable "workload_name" {
  description = "Short name for the workload. Becomes part of resource names."
  type        = string
}

variable "location" {
  description = "Azure region of the VNet, its Network Watcher and the flow-log account (Azure requires all three in one region)."
  type        = string
}

variable "resource_group_name" {
  description = "The region's Network Watcher resource group (rg-iaclab-networkwatcher-<region>): the flow log is the watcher's child, and the pipeline's data role for the key-less account is granted on this group (terraform/shared/identity)."
  type        = string
}

variable "network_watcher_name" {
  description = "The region's Network Watcher (NetworkWatcher_<region>)."
  type        = string
}

variable "vnet_id" {
  description = "Resource ID of the VNet to log - a string, so planning this root never reads the root that owns the VNet."
  type        = string
}

variable "vnet_name" {
  description = "Name of the VNet; the flow log is named flowlog-<vnet_name>."
  type        = string
}

variable "storage_account_name" {
  description = "Globally unique name of the raw flow-log account, e.g. stiaclabflowlogscicdwus."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "storage_account_name must be 3-24 lowercase letters and digits."
  }
}

variable "retention_days" {
  description = "Days the raw records are kept in the account (365 for the agent VNets: the most privileged network)."
  type        = number
}

variable "log_analytics_workspace_id" {
  description = "Resource ID of the workspace receiving the account's delete log (log-iaclab-platform-wus)."
  type        = string
}

variable "traffic_analytics_workspace" {
  description = "The workspace Traffic Analytics writes to: its workspace (customer) GUID, region and resource ID - strings, so a Canada Central plan never reads West US."
  type = object({
    workspace_guid = string
    region         = string
    resource_id    = string
  })
}

variable "storage_delete_lock" {
  description = "CanNotDelete lock on the flow-log account (network evidence)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags for the account and the flow log."
  type        = map(string)
}

# ---- Network firewall (stage 08f): who may reach the account.

variable "firewall_default_action" {
  description = "Requests from anywhere not listed: \"Deny\" (enforced since stage 08f PR 5, after a day of logs showed every real caller is admitted) or \"Allow\" (an emergency, by PR: the rules stay written but nothing is refused)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted: the two agent subnets."
  type        = list(string)
  default     = []
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address (tier 0 and break-glass runs), or none. With Deny it must be an address."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none. If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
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
