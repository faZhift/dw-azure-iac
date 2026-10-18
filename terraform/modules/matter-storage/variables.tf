variable "workload_name" {
  description = "Short workload name used in every resource name (iaclab)."
  type        = string
}

variable "environment" {
  description = "dev or prod (test has no matter storage; prod-dr reads prod's account through its geo-redundant secondary)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "Matter storage exists in dev and prod only (stage 07 design, section 4)."
  }
}

variable "location" {
  description = "Azure region (westus)."
  type        = string
}

variable "location_short" {
  description = "Region code in resource names (wus)."
  type        = string
}

variable "resource_group_name" {
  description = "The environment's resource group."
  type        = string
}

variable "replication_type" {
  description = "RAGRS in prod (the DR app reads the secondary), GRS in dev (owner, 2026-10-18; an encryption scope costs $1.95 a month on RA-GRS, $1.30 on GRS)."
  type        = string

  validation {
    condition     = contains(["GRS", "RAGRS"], var.replication_type)
    error_message = "Matter storage is geo-redundant: GRS or RAGRS."
  }
}

variable "storage_identity_id" {
  description = "Resource ID of the account's user-assigned identity (id-iaclab-matter-<env>-wus, tier 0), used for its customer-managed keys."
  type        = string
}

variable "key_vault_id" {
  description = "The environment's keys-only vault (module matter-keys)."
  type        = string
}

variable "matters" {
  description = <<-EOT
    The matter register (terraform/environments/<env>-matters.json): matter
    ID => status ("open", "closed" or "disposed") and legal hold. Entries are
    never removed; a disposed matter keeps its entry (owner, 2026-10-18).
  EOT
  type = map(object({
    status = string
    legal_hold = object({
      on          = bool
      tag         = string
      instruction = string
    })
  }))

  validation {
    condition     = alltrue([for id, m in var.matters : can(regex("^dw-[0-9]{4}-[0-9]{4}$", id))])
    error_message = "Matter IDs are dw-<year>-<4 digits>."
  }
  validation {
    condition     = alltrue([for m in values(var.matters) : contains(["open", "closed", "disposed"], m.status)])
    error_message = "A matter's status is open, closed or disposed."
  }
  validation {
    condition     = alltrue([for id, m in var.matters : !m.legal_hold.on || m.legal_hold.tag == upper(replace(id, "-", ""))])
    error_message = "A legal hold's tag is the matter ID without hyphens, in capitals (dw-2026-0001 -> DW20260001): 3-23 letters and digits."
  }
  # SOD-07: a hold is released by its own PR before a matter may be
  # disposed - never released as a side effect of a disposal.
  validation {
    condition     = alltrue([for m in values(var.matters) : !(m.status == "disposed" && m.legal_hold.on)])
    error_message = "A matter under legal hold can't be disposed: release the hold (legal_hold.on = false) in its own PR first."
  }
}

variable "log_analytics_workspace_id" {
  description = "The environment's Log Analytics workspace."
  type        = string
}

variable "archive_storage_account_id" {
  description = "This region's write-once archive for the blob logs too; null = Log Analytics only (dev)."
  type        = string
  default     = null
}

variable "firewall_default_action" {
  description = "Deny (as every account since stage 08f) or Allow (an emergency, by PR)."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Allow", "Deny"], var.firewall_default_action)
    error_message = "firewall_default_action must be Allow or Deny."
  }
}

variable "firewall_subnet_ids" {
  description = "Subnets admitted through the firewall: the agent subnets (and, from PR 07-7, the review app's subnet)."
  type        = list(string)
  default     = []
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address (tier 0 and break-glass runs), or none. With Deny it must be an address."
  type        = string
  sensitive   = true
  default     = "none"

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none. If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
  }
}

variable "delete_lock" {
  description = "CanNotDelete lock on the account. false only in a disposition PR (it pauses for the owner's manual verification); back to true afterwards."
  type        = bool
  default     = true
}
