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

variable "declared_secrets" {
  description = <<-EOT
    Application secrets this vault must hold (roadmap R2), by name:
    { "<name>" = { version = <n>, description = "<text>" } }. Names and
    versions only - never values. prod and prod-dr both read the same
    list (terraform/environments/prod-secrets.json), so the DR vault can
    never be missing a secret prod has. Bump a version to rewrite the
    value after changing it in the Azure DevOps Library.
  EOT
  type = map(object({
    version     = number
    description = string
  }))
  default = {}
}

variable "secret_values" {
  description = <<-EOT
    The values for declared_secrets, by name. EPHEMERAL: Terraform never
    writes it to the state or the saved plan file (the plan is a
    downloadable pipeline artifact), so it must be supplied on every
    plan and every apply. In the pipeline it comes from the Azure DevOps
    variable group vg-iaclab-prod-secrets.
  EOT
  type        = map(string)
  default     = {}
  ephemeral   = true
  sensitive   = true
}

variable "data_classification" {
  description = "Data classification tag for this module's resources (POL-DATA classes; owner, 2026-10-08): restricted (regulated data - prod and prod-dr data stores), confidential, internal (all of dev and test) or public. Audited by policy pa-iaclab-audit-data-classification."
  type        = string

  validation {
    condition     = contains(["restricted", "confidential", "internal", "public"], var.data_classification)
    error_message = "data_classification must be restricted, confidential, internal or public."
  }
}

# ---- Network firewall (stage 08f, owner 2026-10-12): who may reach the Key Vault
# ---- over the network, on top of its Entra ID-only access.

variable "purge_protection_enabled" {
  description = "Key Vault purge protection: a deleted vault can't be purged before its 90-day retention ends, so it can always be recovered. Once on it can NEVER be turned off. On in prod and prod-dr (owner, 2026-10-13); off in dev and test so a teardown frees the name at once."
  type        = bool
  default     = false
}

variable "firewall_default_action" {
  description = "Requests from anywhere not listed below: \"Deny\" (enforced since stage 08f PR 5, after a day of logs showed every real caller is admitted) or \"Allow\" (an emergency, by PR: the rules stay written but nothing is refused)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted through the firewall: the two agent subnets (subnet-agents in vnet-iaclab-cicd-wus / -cnc), so either region's pool can run every chain."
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

variable "archive_storage_account_id" {
  description = <<-EOT
    This region's write-once archive (terraform/modules/archive): every
    diagnostic setting in this module also sends its logs there, same
    categories, unchangeable for 365 days (GAP-AU-IMMUTABLE; owner
    2026-10-16). Must be in the resources' own region - Azure Monitor
    writes nowhere else. null = Log Analytics only (dev and test: no
    audit evidence).
  EOT
  type        = string
  default     = null
}

variable "vault_enabled" {
  description = <<-EOT
    false removes the vault, its secrets and its diagnostic setting. Used
    once (PR 3, owner 2026-10-17 to 10-25) to recreate prod's and
    prod-dr's vaults with 90-day soft-delete retention, which Azure sets
    only at creation: false, wait until Azure purges the deleted vault
    (purge protection held the name for its old 7-day retention), then
    true again - now 90 days of waiting, so plan any repeat a quarter
    ahead. With declared secrets still listed it refuses: they would be
    deleted with the vault.
  EOT
  type        = bool
  default     = true

  validation {
    condition     = var.vault_enabled || length(var.declared_secrets) == 0
    error_message = "vault_enabled = false would delete the declared secrets (terraform/environments/prod-secrets.json): remove them from the file first."
  }
}
