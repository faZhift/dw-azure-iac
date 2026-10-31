variable "workload_name" {
  description = "Workload name, part of every resource name (iaclab)."
  type        = string
}

variable "environment" {
  description = "test or prod (dev has no web tier, design section 4)."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "location_short" {
  description = "Short region name in resource names (wus, cnc)."
  type        = string
}

variable "resource_group_name" {
  description = "The environment's resource group."
  type        = string
}

variable "sku_name" {
  description = "F1 (free, no VNet integration): test until wind-down W-4, prod since W-5. B1: prod until W-5, and prod-dr."
  type        = string

  validation {
    condition     = contains(["F1", "B1"], var.sku_name)
    error_message = "The review app runs on F1 (prod since wind-down W-5) or B1 (prod-dr)."
  }
}

variable "always_on" {
  description = <<-EOT
    null (the default): on for every tier but F1, which can't have it. false
    turns it off on a paid tier first - Azure refuses to move a plan to F1
    while an app on it still has always-on (PIR-2026-007), and Terraform
    updates the plan before the app, so the two can't happen in one apply.
  EOT
  type        = bool
  default     = null
}

variable "app_settings" {
  description = "Settings for the app (STORE, DR_MODE...). Nothing secret: the app holds no secret."
  type        = map(string)
  default     = {}
}

variable "user_assigned_identity_id" {
  description = "Prod: the review app's user-assigned identity (tier 0). null = a system-assigned identity with no role (test)."
  type        = string
  default     = null
}

variable "integration_subnet_id" {
  description = "Prod: subnet-app, delegated to Microsoft.Web/serverFarms (PR 07-7a). null = no VNet integration (test, F1)."
  type        = string
  default     = null
}

variable "agent_subnet_id" {
  description = "The pipeline agents' subnet in the app's region: admitted to the main site (smoke test) and the deployment site (deploys). null since the teardown (2026-10-31): no agent rules, and the deployment site admits no one."
  type        = string
  default     = null
}

variable "public_access" {
  description = <<-EOT
    Showcase S-5 (ADR-0015; owner, 2026-10-29): true opens the main site to
    anyone - its access restrictions' default becomes Allow. The deployment
    (SCM) site keeps its own Deny list (the agents only), and HTTPS only,
    TLS 1.2, FTP off and remote debugging off are unchanged. true in prod
    and prod-dr only; test stays private. "Close the door" (docs/operations.md)
    is this back to false.
  EOT
  type        = bool
  default     = false
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address, admitted to the main site, or none."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none. If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
  }
}

variable "log_analytics_workspace_id" {
  description = "The environment's Log Analytics workspace."
  type        = string
}

variable "archive_storage_account_id" {
  description = "This region's write-once archive for the app's logs too (prod); null = Log Analytics only (test)."
  type        = string
  default     = null
}

variable "data_classification" {
  description = "POL-DATA class of what the app shows: internal in test (synthetic data bundled in the package), restricted in prod (client matters)."
  type        = string
}
