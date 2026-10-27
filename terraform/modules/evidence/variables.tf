variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
}

variable "location" {
  description = "Azure region for this evidence copy, e.g. \"westus\"."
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
    Resource ID of the workspace that receives this copy's access logs
    (log-iaclab-platform-wus). Pass it as a string, not from a data
    source, so planning one region never reads another.
  EOT
  type        = string
}

variable "retention_days" {
  description = <<-EOT
    How long every snapshot is immutable (write once, read many), counted
    from when it's written. 365 = PCI DSS's minimum audit-history
    retention (owner's decision, 2026-10-04).
  EOT
  type        = number
  default     = 365

  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 146000
    error_message = "retention_days must be between 1 and 146000 (Azure's limit)."
  }
}

variable "storage_delete_lock" {
  description = "Put a CanNotDelete lock on the storage account (owner's rule: lifting it needs manual verification in the pipeline)."
  type        = bool
  default     = false
}

# ---- Network firewall (stage 08f, owner 2026-10-12): who may reach the evidence account
# ---- over the network, on top of its Entra ID-only access.

variable "firewall_default_action" {
  description = "Requests from anywhere not listed below: \"Deny\" (enforced since stage 08f PR 5, after a day of logs showed every real caller is admitted) or \"Allow\" (an emergency, by PR: the rules stay written but nothing is refused)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted through the firewall: the two agent subnets (subnet-agents in vnet-iaclab-cicd-wus / -cnc), so either region's pool can run every chain, and the region's prod subnet-app (the review app reads public-showcase; showcase S-4a)."
  type        = list(string)
  default     = []
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address (the PC agent: tier 0 and break-glass runs), admitted through the firewall - or none. With firewall_default_action = Deny it must be an address."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none. If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
  }
}

variable "auditor_ip_addresses" {
  description = "External auditors' public IPv4 addresses or CIDR ranges (/8 to /30), separated by commas, admitted for the length of an engagement - or none. From the Library secret AUDITOR_IP_ADDRESSES (vg-iaclab-contacts); a missing secret counts as none. Evidence accounts only: an auditor reads the evidence site and nothing else."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition = contains(["", "none", "$(auditor_ip_addresses)"], lower(trimspace(var.auditor_ip_addresses))) || alltrue([
      for a in split(",", var.auditor_ip_addresses) :
      can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])(/([89]|[12][0-9]|30))?$", trimspace(a))) || trimspace(a) == ""
    ])
    error_message = "auditor_ip_addresses must be none, or public IPv4 addresses or CIDR ranges (/8 to /30; Azure Storage refuses /31 and /32 - write a single address without a prefix) separated by commas. Check AUDITOR_IP_ADDRESSES in vg-iaclab-contacts."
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
