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
