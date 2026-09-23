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
  description = "Azure region for everything this module creates."
  type        = string
  default     = "northcentralus"
}
