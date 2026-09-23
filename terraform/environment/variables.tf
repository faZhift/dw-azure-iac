variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string
  default     = "iaclab"

  validation {
    condition     = length(var.workload_name) >= 3 && length(var.workload_name) <= 10
    error_message = "workload_name must be 3-10 characters."
  }
}

variable "environment" {
  description = "Deployment environment. Drives naming and, later, SKU selection."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "location" {
  description = "Azure region for everything in this config. Fixed project-wide."
  type        = string
  default     = "northcentralus"
}
