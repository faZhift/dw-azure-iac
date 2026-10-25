variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
}

variable "location" {
  description = "Azure region for this archive, e.g. \"westus\". Azure Monitor writes a resource's logs only to an archive in the resource's own region."
  type        = string
}

variable "location_short" {
  description = <<-EOT
    Short code for var.location, used in resource names ("wus" West US,
    "cnc" Canada Central, "ncus" North Central US). Stated by the calling
    root so names are predictable from its main.tf alone.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2,5}$", var.location_short))
    error_message = "location_short must be 2-5 lowercase letters."
  }
}

variable "log_analytics_workspace_id" {
  description = <<-EOT
    Resource ID of the workspace that receives this archive's own access
    logs (log-iaclab-platform-wus). Pass it as a string, not from a data
    source, so planning one region never reads another.
  EOT
  type        = string
}

variable "retention_days" {
  description = <<-EOT
    How long every file is immutable (write once, read many), counted
    from when it's written; deleted the day after. 365 = the log
    retention standard (STD-RETENTION; PCI DSS 10.5.1's 12 months).
  EOT
  type        = number
  default     = 365

  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 146000
    error_message = "retention_days must be between 1 and 146000 (Azure's limit)."
  }
}

variable "immutability_state" {
  description = <<-EOT
    The account's default immutability policy: "Locked" (can only be
    lengthened - one-way; PR 2c, owner 2026-10-25, after a week of
    verified arrivals) or "Unlocked" (can still be shortened or removed;
    only for a new archive's first days, to prove the wiring).
  EOT
  type        = string
  default     = "Locked"

  validation {
    condition     = contains(["Unlocked", "Locked"], var.immutability_state)
    error_message = "immutability_state must be Unlocked or Locked."
  }
}

variable "storage_delete_lock" {
  description = "Put a CanNotDelete lock on the storage account (owner's rule: lifting it needs manual verification in the pipeline)."
  type        = bool
  default     = false
}

# ---- Network firewall (stage 08f): who may reach the archive over the
# ---- network, on top of its Entra ID-only access.

variable "firewall_default_action" {
  description = "Requests from anywhere not listed: \"Deny\" (normal) or \"Allow\" (an emergency, by PR: the rules stay written but nothing is refused)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted through the firewall: the two agent subnets (subnet-agents in vnet-iaclab-cicd-wus / -cnc), so either region's pool can write state copies."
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
