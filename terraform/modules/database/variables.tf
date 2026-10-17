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

variable "restore_from_recoverable_database_id" {
  description = <<-EOT
    Geo-restore instead of creating an empty database: the ID of another
    server's geo-restorable database, e.g.
    /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Sql/servers/<server>/recoverabledatabases/<db>
    ("recoverabledatabases" in lowercase - the azurerm provider rejects
    other spellings).
    Basic (use_free_offer = false) only - free-offer databases have no
    geo-backups. null (the default) = a new, empty database.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.restore_from_recoverable_database_id == null || !var.use_free_offer
    error_message = "Geo-restore needs use_free_offer = false: free-offer databases can't be geo-restored."
  }
}

variable "copy_from_database_id" {
  description = <<-EOT
    Build this database as a DATABASE COPY of a live database on another
    server (any region), e.g.
    /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Sql/servers/<server>/databases/<db>
    The planned failback path: exact as of when the copy finishes, but the
    source's region has to be up. Setting it on an existing database
    REPLACES that database. null (the default) = not a copy.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.copy_from_database_id == null || var.restore_from_recoverable_database_id == null
    error_message = "Set copy_from_database_id OR restore_from_recoverable_database_id, not both."
  }
}

variable "restore_test_database" {
  description = <<-EOT
    Optional TEMPORARY second database for a failback drill, built from
    another server's data: { name, method, source_id }.
    method "georestore": source_id is a .../recoverabledatabases/<db> ID
    (works even with the source's region down). method "copy": source_id
    is a live .../databases/<db> ID. null (the default) = none.
  EOT
  type = object({
    name      = string
    method    = string
    source_id = string
  })
  default = null

  validation {
    condition     = var.restore_test_database == null || contains(["georestore", "copy"], try(var.restore_test_database.method, ""))
    error_message = "restore_test_database.method must be \"georestore\" or \"copy\"."
  }
}

variable "long_term_retention" {
  description = <<-EOT
    Long-term backup retention for the Basic database, as ISO 8601
    durations: weekly (e.g. "P4W" = keep each week's backup 4 weeks) and
    monthly (e.g. "P12M" = keep the first backup of each month 12 months).
    null = none (dev and test: the free offer has no long-term backups).
  EOT
  type = object({
    weekly  = string
    monthly = string
  })
  default = null
}

variable "ltr_immutability_mode" {
  description = <<-EOT
    Time-based immutability for the long-term backups: "Unlocked" (in
    place but releasable - proves the wiring), "Locked" (one-way: new
    backups can't be deleted until they expire, and the server can't be
    deleted while any exists) or null (none). Needs long_term_retention.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.ltr_immutability_mode == null || contains(["Unlocked", "Locked"], coalesce(var.ltr_immutability_mode, "none"))
    error_message = "ltr_immutability_mode must be Unlocked, Locked or null."
  }
}

variable "backup_storage_redundancy" {
  description = <<-EOT
    Where a Basic database's backups are kept: "Geo" (copied to the
    region's official pair - what makes geo-restore possible) or "Local".
    Ignored for free-offer databases, which are always Local.
  EOT
  type        = string
  default     = "Geo"

  validation {
    condition     = contains(["Geo", "Local"], var.backup_storage_redundancy)
    error_message = "backup_storage_redundancy must be Geo or Local."
  }
}

variable "sql_admin_group_name" {
  description = "Display name of the server's Microsoft Entra admin group inside SQL (a label; the group is identified by var.sql_admin_group_object_id)."
  type        = string
  default     = "grp-iaclab-sql-admins"
}

variable "sql_admin_group_object_id" {
  description = "Object ID of the Entra security group grp-iaclab-sql-admins (defined in terraform/shared/identity, tier 0; its output sql_admin_group_object_id), which becomes every SQL server's Entra admin."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.sql_admin_group_object_id))
    error_message = "sql_admin_group_object_id must be the group's object ID (a GUID) - output sql_admin_group_object_id of terraform/shared/identity."
  }
}

variable "admin_ip_address" {
  description = "The owner's public IPv4 address for the allow-admin-pc SQL firewall rule (Library secret ADMIN_IP_ADDRESS). \"\" or \"none\" = no rule."
  type        = string
  sensitive   = true

  validation {
    condition     = contains(["", "none"], lower(trimspace(var.admin_ip_address))) || can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", trimspace(var.admin_ip_address)))
    error_message = "admin_ip_address must be an IPv4 address, or none (no SQL firewall rule for the owner). If it reads $(ADMIN_IP_ADDRESS), the secret is missing from the Library variable group vg-iaclab-contacts - see docs/01-cicd-setup.md, Step 8."
  }
}

variable "connection_address" {
  description = "Address written into the sql-connection-string secret instead of the server's own name - prod and prod-dr pass the DNS alias sqlalias-iaclab-prod.database.windows.net (terraform/shared/sqlalias). null: the server's own name."
  type        = string
  default     = null

  validation {
    condition     = var.connection_address == null || endswith(coalesce(var.connection_address, "x"), ".database.windows.net")
    error_message = "connection_address must end in .database.windows.net - Azure SQL's TLS certificate only covers that domain."
  }
}

variable "app_subnet_id" {
  description = "subnet-app's ID. Must have the Microsoft.Sql service endpoint; the server's virtual network rule admits it."
  type        = string
}

variable "key_vault_id" {
  description = "The environment's Key Vault, where the connection string is written - or null while the environment has none (the secrets module's vault_enabled = false; set write_connection_string = false with it). The runner needs Key Vault Secrets Officer on it."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace the server's audit log (logins and queries) is sent to."
  type        = string
}

variable "data_classification" {
  description = "Data classification tag for this module's resources (POL-DATA classes; owner, 2026-10-08): restricted (regulated data - prod and prod-dr data stores), confidential, internal (all of dev and test) or public. Audited by policy pa-iaclab-audit-data-classification."
  type        = string

  validation {
    condition     = contains(["restricted", "confidential", "internal", "public"], var.data_classification)
    error_message = "data_classification must be restricted, confidential, internal or public."
  }
}

variable "agent_subnet_id" {
  description = <<-EOT
    The agent subnet in THIS server's region (stage 08f): subnet-agents in
    vnet-iaclab-cicd-wus or -cnc. Microsoft.Sql service endpoints work only
    within one region, so each region's SQL server admits its own region's
    pool - whose chain runs that server's checks. null: no rule.
  EOT
  type        = string
  default     = null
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

variable "write_connection_string" {
  description = "Write the connection string into key_vault_id. false only while the environment's vault is removed (PR 3, 2026-10-17) - the same value as the secrets module's vault_enabled."
  type        = bool
  default     = true
}
