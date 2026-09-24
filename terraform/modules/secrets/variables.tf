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
  description = "Azure region for everything this module creates."
  type        = string
  default     = "northcentralus"
}

variable "resource_group_name" {
  description = "Resource group the Key Vault goes in (the environment's own)."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace the vault's audit log (who read which secret, when) is sent to."
  type        = string
}
