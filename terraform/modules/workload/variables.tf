variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string

  validation {
    condition     = length(var.workload_name) >= 3 && length(var.workload_name) <= 10
    error_message = "workload_name must be 3-10 characters."
  }
}

variable "environment" {
  description = "Deployment environment. Drives naming and, later, SKU selection."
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
