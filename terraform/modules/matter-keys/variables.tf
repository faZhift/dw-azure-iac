variable "workload_name" {
  description = "Short workload name used in every resource name (iaclab)."
  type        = string
}

variable "environment" {
  description = "Environment name in resource names: dev or prod (test and prod-dr have no matter keys - test has no matter storage; prod-dr reads prod's)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "Matter keys exist in dev and prod only (stage 07 design, section 4)."
  }
}

variable "location" {
  description = "Azure region for the vault and its resource group (westus)."
  type        = string
}

variable "location_short" {
  description = "Region code in resource names (wus)."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "The environment's Log Analytics workspace, for the vault's diagnostic setting."
  type        = string
}

variable "archive_storage_account_id" {
  description = "This region's write-once archive (terraform/modules/archive) for the vault's logs too; null = Log Analytics only (dev: no audit evidence)."
  type        = string
  default     = null
}

variable "firewall_default_action" {
  description = "Requests from anywhere not listed: Deny (as every vault since stage 08f) or Allow (an emergency, by PR)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted through the firewall: the two agent subnets."
  type        = list(string)
  default     = []
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address (tier 0 and break-glass runs), admitted through the firewall - or none. With Deny it must be an address."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none. If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
  }
}

variable "delete_locks" {
  description = "CanNotDelete lock on the vault. false only in a PR that must delete it (that PR pauses for the owner's manual verification); back to true afterwards."
  type        = bool
  default     = true
}
