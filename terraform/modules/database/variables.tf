variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string

  validation {
    condition     = length(var.workload_name) >= 3 && length(var.workload_name) <= 10
    error_message = "workload_name must be 3-10 characters."
  }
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
  description = "Resource group the server goes in (the environment's own)."
  type        = string
}

variable "use_free_offer" {
  description = <<-EOT
    true: Azure SQL's free offer (serverless General Purpose, locally
    redundant backups, no geo-restore). false: Basic with geo-redundant
    backups (geo-restore possible). Can't be flipped on an existing
    database - changing it replaces the database, data included.
  EOT
  type        = bool
}

variable "create_database" {
  description = <<-EOT
    false: the server, its firewall, auditing and connection-string secret
    only - no database. For the pre-staged Disaster Recovery copy of prod
    (environments/prod-dr), whose database only ever arrives by restoring
    prod's backups there.
  EOT
  type        = bool
  default     = true
}

variable "admin_login_label" {
  description = "Display name of the Entra admin inside SQL. Only a label - the admin is identified by object ID (whoever runs Terraform)."
  type        = string
  default     = "sqladmin-iaclab"
}

variable "app_subnet_id" {
  description = "subnet-app's ID. Must have the Microsoft.Sql service endpoint; the server's virtual network rule admits it."
  type        = string
}

variable "key_vault_id" {
  description = "The environment's Key Vault, where the connection string is written. The runner needs Key Vault Secrets Officer on it."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace the server's audit log (logins and queries) is sent to."
  type        = string
}
