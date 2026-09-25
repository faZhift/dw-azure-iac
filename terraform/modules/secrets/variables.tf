variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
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
  description = "Resource group the Key Vault goes in (the environment's own)."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace the vault's audit log (who read which secret, when) is sent to."
  type        = string
}
