# Database: one Azure SQL logical server and one database per
# environment. dev and test use Azure SQL's free offer; prod uses Basic
# with geo-redundant backups, so it can be geo-restored to Canada Central
# (stage 06). See terraform/modules/database/README.md.

terraform {
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
    }
    # Microsoft's provider for calling any Azure API directly. Needed only
    # for the free-offer database: azurerm has no argument for it, and a
    # database can't be converted to the free offer after it's created.
    azapi = {
      source = "Azure/azapi"
    }
  }
}

# Only for the tenant ID (the same for every identity in ETSU's tenant).
# The server's admin is NOT "whoever runs Terraform" any more (stage 08c):
# it's the group var.sql_admin_group_object_id.
data "azurerm_client_config" "current" {}

locals {
  # The owner's SQL access from home (owner, 2026-10-10): the address comes
  # from the Library secret ADMIN_IP_ADDRESS, not from looking up the agent's
  # own address - pipeline agents are Azure VMs with a new address on every
  # run. "" or "none" = no rule at all, so no standing network path to SQL.
  admin_ip_rule = nonsensitive(!contains(["", "none"], lower(trimspace(var.admin_ip_address))))
}

resource "azurerm_mssql_server" "this" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_113:Public endpoint needed until stage 07 (agent outside Azure); Entra-only login, firewall allows only the admin IP
  #checkov:skip=CKV2_AZURE_45:Private endpoint planned for prod in stage 07; the agent outside Azure needs the public endpoint until then
  #checkov:skip=CKV2_AZURE_2:Vulnerability assessment needs Defender for SQL (about $15/server/month): budget (GAP-RA-SQL-VA)
  #checkov:skip=CKV_AZURE_24:Auditing goes to Log Analytics, kept 365 days; retention_in_days only applies to a storage target
  # Globally unique across ALL of Azure (it becomes
  # <name>.database.windows.net).
  name                = "sql-${var.workload_name}-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  version             = "12.0" # the only version Azure SQL Database offers - not the SQL Server release
  minimum_tls_version = "1.2"

  # Reachable over the internet, but the server firewall below admits only
  # your PC and subnet-app, and every login still needs Entra ID. Prod
  # moves to a private endpoint in stage 07, when there's an app to use it.
  public_network_access_enabled = true

  # Entra-only: no SQL logins or passwords exist on this server at all.
  # The admin is a GROUP, grp-iaclab-sql-admins (owner, 2026-10-10;
  # defined in terraform/shared/identity): admin rights come from membership (the
  # owner and the pipeline identities), not from whoever ran Terraform last.
  # login_username is the group's display name inside SQL; object_id is what
  # actually identifies it.
  azuread_administrator {
    login_username              = var.sql_admin_group_name
    object_id                   = var.sql_admin_group_object_id
    tenant_id                   = data.azurerm_client_config.current.tenant_id
    azuread_authentication_only = true
  }

  tags = local.common_tags
}

# ---------------------------------------------------------------------
# The database. At most one of these two exists per environment - none
# at all when create_database = false (the pre-staged Disaster Recovery
# server, whose database only arrives by restore).
#
# The name has NO region in it (sqldb-iaclab-prod, not ...-prod-wus): it
# is part of every client's connection string, and a copy restored into
# another region must keep the same name so those strings still work.
# ---------------------------------------------------------------------

# dev and test: the free offer. 100,000 vCore-seconds, 32 GB of data and
# 32 GB of backups free per database per month, up to 10 per
# subscription. Serverless: pauses after 60 idle minutes (no compute
# used), resumes on the next login (the first connection gets error 40613
# for about a minute - apps retry). If the monthly allowance runs out it
# pauses until the 1st rather than billing. Backups are locally redundant
# only (the offer requires it), so these can't be geo-restored - dev and
# test are rebuilt from code, not restored.
resource "azapi_resource" "database_free" {
  count = var.create_database && var.use_free_offer ? 1 : 0

  type      = "Microsoft.Sql/servers/databases@2023-08-01"
  name      = local.database_name
  parent_id = azurerm_mssql_server.this.id
  location  = var.location

  body = {
    sku = {
      name     = "GP_S_Gen5" # General Purpose, Serverless, standard-series (Gen5) hardware
      tier     = "GeneralPurpose"
      family   = "Gen5"
      capacity = 1 # max vCores; lower max = the free seconds last longer
    }
    properties = {
      useFreeLimit                = true
      freeLimitExhaustionBehavior = "AutoPause" # never bill; the alternative can't be switched back
      minCapacity                 = 0.5
      # Minutes idle before pausing. Must stay at Azure's default of 60:
      # with freeLimitExhaustionBehavior = "AutoPause", Azure refuses any
      # other value ("Only default value for auto pause delay is allowed
      # for Free Limit database with auto pause exhaustion behavior") -
      # 15 was tried in stage 05's first deploy and failed.
      autoPauseDelay                   = 60
      maxSizeBytes                     = 34359738368 # 32 GB, the free offer's limit
      requestedBackupStorageRedundancy = "Local"
    }
  }

  tags = local.common_tags
}

# prod: Basic (5 DTU - Database Transaction Units), about $5/month.
# Geo-redundant backups are what make geo-restore possible: Azure copies
# every backup to the paired region's storage, and a geo-restore can
# rebuild the database from them in any region (stage 06 targets Canada
# Central).
resource "azurerm_mssql_database" "basic" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_224:Ledger (tamper-evidence) not needed for this data; auditing records every change
  #checkov:skip=CKV_AZURE_229:Zone redundancy is not available on the Basic tier (budget); geo-restore covers region loss
  count = var.create_database && !var.use_free_offer ? 1 : 0

  name      = local.database_name
  server_id = azurerm_mssql_server.this.id

  # Normally a new, empty database. Instead, it can be built from another
  # server's data (stage 06):
  # - restore_from_recoverable_database_id: GEO-RESTORE from that server's
  #   geo-redundant backups - how the Disaster Recovery copy gets its data,
  #   and the failback path when the DR region itself is down.
  # - copy_from_database_id: a DATABASE COPY of a live database, exact as
  #   of when the copy finishes - the planned failback path.
  # Changing either on an existing database REPLACES it (deletes, then
  # rebuilds from the source) - exactly what a failback needs, and the
  # plan's "1 to destroy" is what the approval gate shows.
  create_mode = (
    var.copy_from_database_id != null ? "Copy" :
    var.restore_from_recoverable_database_id != null ? "Recovery" : "Default"
  )
  recover_database_id         = var.restore_from_recoverable_database_id
  creation_source_database_id = var.copy_from_database_id

  sku_name             = "Basic"
  max_size_gb          = 2 # Basic's maximum
  storage_account_type = var.backup_storage_redundancy

  short_term_retention_policy {
    retention_days = 7 # point-in-time restore window; Basic's maximum
  }

  # Long-term backups (GAP-CP-LTR): full backups kept for weeks or months,
  # beyond the 7-day point-in-time window. They outlive the database - a
  # deleted database's long-term backups stay restorable until they expire.
  dynamic "long_term_retention_policy" {
    for_each = var.long_term_retention == null ? [] : [var.long_term_retention]

    content {
      weekly_retention  = long_term_retention_policy.value.weekly
      monthly_retention = long_term_retention_policy.value.monthly
    }
  }

  tags = local.common_tags
}

# Write-once long-term backups (GAP-CP-IMMUTABLE-BACKUP; owner
# 2026-10-16): a backup Azure SQL takes under this policy can't be
# deleted or changed until it expires - not by an Owner, not by Microsoft
# support. Set through the Azure API directly: azurerm 4.81 has an
# `immutable_backups_enabled` argument, but its request builder sends only
# the retention periods, so setting it would change nothing in Azure.
#
# What the mode means (Microsoft: "Backups aren't immutable until the
# policy is locked"):
#   Unlocked - the policy is in place and visible, but the backups it
#              marks can still be released. Used first, to prove the
#              wiring (2026-10-16 to 10-25).
#   Locked   - one-way (prod and prod-dr since PR 2c). New backups are immutable for their whole
#              retention, and Azure refuses to delete this SQL SERVER
#              while any of them exists (up to 12 months for prod's
#              monthly backups). No flow here deletes the server: drills
#              use separate databases, and a real failback replaces the
#              database, not the server.
# Not retroactive in either mode: only backups taken after the change.
resource "azapi_update_resource" "ltr_immutability" {
  count = var.create_database && !var.use_free_offer && var.long_term_retention != null && var.ltr_immutability_mode != null ? 1 : 0

  type        = "Microsoft.Sql/servers/databases/backupLongTermRetentionPolicies@2025-01-01"
  resource_id = "${azurerm_mssql_database.basic[0].id}/backupLongTermRetentionPolicies/default"

  # The retention periods are repeated so the request is complete on its
  # own; they match the long_term_retention_policy block above.
  body = {
    properties = {
      weeklyRetention           = var.long_term_retention.weekly
      monthlyRetention          = var.long_term_retention.monthly
      timeBasedImmutability     = "Enabled"
      timeBasedImmutabilityMode = var.ltr_immutability_mode
    }
  }

  # Sent, never compared. Azure stores "no yearly backups" as
  # yearlyRetention PT0S with weekOfYear 0, but refuses that same pair on
  # a write ("WeekOfYear is required to be set between 1 and 52 in order
  # to set yearly retention" - Apply Prod, #20261016.6). azurerm always
  # sends week 1, which is why its writes pass; this sends the same. In
  # `body`, the stored 0 would differ from the 1 sent on every plan, and
  # each nightly drift run would report a change. sensitive_body is
  # azapi's place for properties that go into the request but are not
  # read back (nothing here is secret).
  sensitive_body = {
    properties = {
      yearlyRetention = "PT0S"
      weekOfYear      = 1
    }
  }

  lifecycle {
    # azurerm rewrites the whole policy, without these two properties,
    # whenever it changes the database's retention - and a real failback
    # replaces the database. Either way, set immutability again in the
    # same run.
    replace_triggered_by = [azurerm_mssql_database.basic[0]]
  }
}

# A second, TEMPORARY database built from another server's data - the
# failback drill (stage 06c): proves prod's data can come back from the
# Disaster Recovery server into this one, without touching the real
# database. Exists only while restore_test_database is set; removing it
# deletes this copy. Local backups: it's thrown away after the drill.
resource "azurerm_mssql_database" "restore_test" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_224:Ledger (tamper-evidence) not needed for this data; auditing records every change
  #checkov:skip=CKV_AZURE_229:Zone redundancy is not available on the Basic tier (budget); geo-restore covers region loss
  count = var.restore_test_database == null ? 0 : 1

  name      = var.restore_test_database.name
  server_id = azurerm_mssql_server.this.id

  create_mode                 = var.restore_test_database.method == "copy" ? "Copy" : "Recovery"
  recover_database_id         = var.restore_test_database.method == "georestore" ? var.restore_test_database.source_id : null
  creation_source_database_id = var.restore_test_database.method == "copy" ? var.restore_test_database.source_id : null

  sku_name             = "Basic"
  max_size_gb          = 2
  storage_account_type = "Local"

  short_term_retention_policy {
    retention_days = 7
  }

  tags = local.common_tags
}

locals {
  database_name = "sqldb-${var.workload_name}-${var.environment}"
  database_id = (
    var.create_database ? (var.use_free_offer ? azapi_resource.database_free[0].id : azurerm_mssql_database.basic[0].id) : null
  )
}

# ---------------------------------------------------------------------
# Server firewall. Azure SQL's built-in firewall, checked before any
# login: requests from anywhere else are refused at the door.
# ---------------------------------------------------------------------

resource "azurerm_mssql_firewall_rule" "admin_pc" {
  count = local.admin_ip_rule ? 1 : 0

  name             = "allow-admin-pc"
  server_id        = azurerm_mssql_server.this.id
  start_ip_address = trimspace(var.admin_ip_address)
  end_ip_address   = trimspace(var.admin_ip_address)
}

# The rule existed before it had a count (stage 05); re-label, don't recreate.
moved {
  from = azurerm_mssql_firewall_rule.admin_pc
  to   = azurerm_mssql_firewall_rule.admin_pc[0]
}

# Traffic from subnet-app arrives over the Microsoft.Sql service endpoint
# (enabled on the subnet by the networking module), which carries the
# subnet's identity - this rule admits it.
resource "azurerm_mssql_virtual_network_rule" "app_subnet" {
  name      = "allow-subnet-app"
  server_id = azurerm_mssql_server.this.id
  subnet_id = var.app_subnet_id
}

# The pipeline's own region's agent subnet (stage 08f): its post-deploy
# checks - the Disaster Recovery drill's logins - run on that region's
# pool, over the subnet's Microsoft.Sql service endpoint. Same region
# only: SQL service endpoints don't cross regions, and each server's
# checks run in its own region's chain. Before 08f they needed the PC.
resource "azurerm_mssql_virtual_network_rule" "agents" {
  count = var.agent_subnet_id == null ? 0 : 1

  name      = "allow-subnet-agents"
  server_id = azurerm_mssql_server.this.id
  subnet_id = var.agent_subnet_id
}

# ---------------------------------------------------------------------
# Connection string, in the environment's Key Vault. No password in it:
# "Active Directory Default" makes the client sign in as whatever
# identity it's running as (you via `az login`; later the app's managed
# identity). The same secret name in every environment means the app's
# code never changes between them. The address is the server's own
# name, or - for prod and its DR copy - the DNS alias from
# terraform/shared/sqlalias (connection_address), which follows prod's
# database through a failover.
# ---------------------------------------------------------------------

resource "azurerm_key_vault_secret" "connection_string" {
  # No vault (the secrets module's vault_enabled = false), no connection
  # string; it is written again when the vault returns. A plain switch, not
  # "key_vault_id is null": a vault being created has no ID until apply, and
  # Terraform can't plan a count it doesn't know.
  count = var.write_connection_string ? 1 : 0

  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_41:Rotation is by pull request (a version bump); a hard expiry would silently break whatever uses it
  name         = "sql-connection-string"
  key_vault_id = var.key_vault_id
  content_type = "ADO.NET connection string (Entra ID auth, no password)"
  value = join(";", [
    "Server=tcp:${coalesce(var.connection_address, azurerm_mssql_server.this.fully_qualified_domain_name)},1433",
    "Database=${local.database_name}",
    "Authentication=Active Directory Default",
    "Encrypt=True",
    "TrustServerCertificate=False",
    "Connection Timeout=60", # room for a paused free-offer database to resume
  ])
  tags = local.common_tags

  depends_on = [azapi_resource.database_free, azurerm_mssql_database.basic]
}

# ---------------------------------------------------------------------
# Auditing to Log Analytics. Server-level auditing covers every database
# on the server: logins (successful and failed) and every query batch.
# Azure's pattern for a Log Analytics destination is a diagnostic setting
# on the server's hidden `master` database, plus the auditing policy
# pointing at "Azure Monitor". The setting must exist first.
# ---------------------------------------------------------------------

# Every log category, listed one by one (owner, 2026-10-14): Azure
# Policy's HITRUST diagnostic check (7f89b1eb) passes only when no
# category is off. The audit records are SQLSecurityAuditEvents (for EVERY
# database on the server, not just master) and DevOpsOperationsAudit
# (Microsoft support engineers' actions, policy below); the rest is
# performance telemetry - measured in dev for 5 days at 0.04 MB, i.e.
# free. Listed rather than the "allLogs" group: Azure reports a group
# setting with the "audit" group switched off, which fails the check, and
# a category Microsoft adds later shows up as off (non-compliant) instead
# of arriving unreviewed.
locals {
  sql_log_categories = [
    "SQLSecurityAuditEvents", "DevOpsOperationsAudit", "Errors", "Deadlocks", "Blocks", "Timeouts",
    "SQLInsights", "AutomaticTuning", "QueryStoreRuntimeStatistics", "QueryStoreWaitStatistics", "DatabaseWaitStatistics",
  ]
}

resource "azurerm_monitor_diagnostic_setting" "sql_audit" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = "${azurerm_mssql_server.this.id}/databases/master"
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  dynamic "enabled_log" {
    for_each = local.sql_log_categories
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_mssql_server_extended_auditing_policy" "this" {
  server_id              = azurerm_mssql_server.this.id
  log_monitoring_enabled = true # send to Azure Monitor (the diagnostic setting above), no storage account

  depends_on = [azurerm_monitor_diagnostic_setting.sql_audit]
}

# Microsoft support operations auditing: if a Microsoft support engineer
# ever works on this server (during a support case), what they did is
# recorded under DevOpsOperationsAudit on master's setting above. Free.
resource "azurerm_mssql_server_microsoft_support_auditing_policy" "this" {
  server_id              = azurerm_mssql_server.this.id
  log_monitoring_enabled = true

  depends_on = [azurerm_monitor_diagnostic_setting.sql_audit]
}

# The database's own setting: the same categories. Its SQLSecurityAuditEvents
# stays empty - auditing is set at the server, so this database's logins
# and queries arrive through master's setting (verified 2026-09-26) - and
# the dev measurement (every category, 2026-10-09 to 10-14) confirmed no
# duplicate audit records.
resource "azurerm_monitor_diagnostic_setting" "database" {
  count = var.create_database ? 1 : 0

  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = local.database_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  dynamic "enabled_log" {
    for_each = local.sql_log_categories
    content {
      category = enabled_log.value
    }
  }
}

# The failback drill's database gets the same setting, for as long as it
# exists (same name is fine: setting names are unique per resource).
resource "azurerm_monitor_diagnostic_setting" "restore_test" {
  count = var.restore_test_database == null ? 0 : 1

  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_mssql_database.restore_test[0].id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  dynamic "enabled_log" {
    for_each = local.sql_log_categories
    content {
      category = enabled_log.value
    }
  }
}

locals {
  common_tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
    # POL-DATA class, set per environment (audited by Azure Policy).
    data_classification = var.data_classification
  }
}

# The connection string gained a count (PR 3a): same object, index 0.
moved {
  from = azurerm_key_vault_secret.connection_string
  to   = azurerm_key_vault_secret.connection_string[0]
}
