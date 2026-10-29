terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Only for the free-offer SQL databases - see modules/database.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No explicit credentials: relies on `az login` on whichever machine runs
# this - your PC locally, or the self-hosted agent in CI. See
# docs/01-cicd-setup.md for why.
provider "azurerm" {
  # The flow-log account has shared keys off (identity only), so the
  # provider reaches its data plane with Entra ID, not the account key.
  storage_use_azuread = true

  features {
    # Stated explicitly (these are also the provider defaults) because
    # they're what makes Key Vault soft-delete a non-issue for Terraform:
    # `destroy` purges the vault so its name is freed immediately, and a
    # create that finds a soft-deleted vault of the same name recovers it
    # instead of failing. This vault has purge protection on (owner,
    # 2026-10-13), so a destroy can't purge it: it stays recoverable for
    # its 90-day retention - see terraform/modules/secrets/README.md.
    # (Recovery was off for PR 3, 2026-10-17 to 10-25, while the vault was
    # recreated with that retention.)
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true

      # Matter keys (stage 07, PR 07-7a; prod's from PR 07-7b): a destroyed
      # key stays soft-deleted - purge protection forbids an early purge,
      # and the disposition's 90-day wait is the point (crypto-shredding,
      # STD-CRYPTO section 4). And a key created with a deleted key's name
      # must fail, never quietly recover the deleted key: that would
      # un-shred a disposed matter. In prod-dr too, for parity (it holds no
      # matter keys).
      purge_soft_deleted_keys_on_destroy = false
      recover_soft_deleted_keys          = false
    }

    # Traffic Analytics makes Azure create two resources of its own in
    # this environment's resource group (a data collection endpoint and
    # rule, named NWTA-...). Terraform doesn't manage them, and by default
    # refuses to delete a resource group that still contains anything it
    # doesn't manage - which would make every destroy (teardowns, region
    # moves, DR drills) fail partway, leaving the environment half gone.
    # The trade-off: anything hand-created in these resource groups is
    # deleted with them. They're Terraform-owned - change them only
    # through code.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

# Same sign-in as azurerm: whatever `az login` is using.
provider "azapi" {}

# Where this environment lives. Every resource name ends in
# location_short, so moving regions is these two lines (plus the
# flow-log storage account name below, which has to be spelled out).
# ---------------------------------------------------------------------
# Disaster Recovery (DR): a pre-staged copy of prod in Canada Central
# (stage 06). Same modules and same environment name ("prod") as
# environments/prod - so every name reads "...-prod-cnc" - holding
# everything that costs nothing while idle. The one thing missing is the
# database: create_database = false below. In a failover (or a drill),
# prod's database is restored onto this server; nothing else has to be
# built. See docs/roadmap.md, stage 06.
#
# Must stay the SAME BUILD as environments/prod (roadmap R2): Validate runs
# scripts/check-dr-parity.py, which fails on any difference not in its
# list of intended ones (ALLOWED) - change both in the same PR.
#
# Must stay SELF-CONTAINED: no reference of any kind to West US
# resources (no data sources, no remote state, no peering to prod's
# VNets). It has to deploy at the one moment West US is unreachable.
# ---------------------------------------------------------------------
locals {
  location       = "canadacentral"
  location_short = "cnc"

  # This region's write-once archive (terraform/modules/archive): every
  # diagnostic setting below also sends its logs there (owner, 2026-10-16).
  archive_storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-${local.location_short}/providers/Microsoft.Storage/storageAccounts/stiaclabarchive${local.location_short}"

  # THE DR MODE, changed only by pull request (docs/03-dr-runbook.md):
  #   "off"      - no database here (normal; costs nothing).
  #   "drill"    - geo-restore prod's database onto sql-iaclab-prod-cnc as
  #                sqldb-iaclab-prod, plus the DRILL alias
  #                sqlalias-iaclab-drill pointing at this server. Real
  #                clients are untouched: prod's own alias doesn't move.
  #                The pipeline then logs in through the drill alias to
  #                prove the copy is usable.
  #   "failover" - the same restore, no drill alias. In the SAME PR, set
  #                point_prod_alias_at_dr_server = true in
  #                terraform/shared/sqlalias to send clients here.
  # Back to "off" DELETES the restored database - in a real failover, only
  # after failing back (the runbook's order matters).
  dr_mode = "off"

  # Anything other than the three modes above fails the plan here.
  restore_prod_database = { off = false, drill = true, failover = true }[local.dr_mode]
  create_drill_alias    = local.dr_mode == "drill"

  # DELETE LOCKS on this environment's storage (lock-iaclab-cannotdelete),
  # changed only by pull request. false lifts them, for a change that
  # must delete the flow-log account or its diagnostic setting (drills
  # and failovers don't touch it). A PR that lifts a lock pauses for the
  # owner's manual verification. Back to true afterwards.
  storage_delete_locks = true

  # Where the geo-backups come from: prod's database in West US. Just an
  # ID string - nothing here contacts West US at plan time, so this
  # environment still deploys while West US is down.
  prod_recoverable_database_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Sql/servers/sql-iaclab-prod-wus/recoverabledatabases/sqldb-iaclab-prod" # "recoverabledatabases" lowercase: the azurerm provider rejects any other spelling
}

module "workload" {
  source = "../../modules/workload"

  workload_name  = "iaclab"
  environment    = "prod"
  location       = local.location
  location_short = local.location_short
}

module "networking" {
  source = "../../modules/networking"

  workload_name       = "iaclab"
  environment         = "prod"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  # Never overlaps prod's 10.4/10.5, so the two can be connected later
  # (peering, VPN) without renumbering.
  dmz_vnet_cidr      = "10.8.0.0/16"
  dmz_subnet_cidr    = "10.8.1.0/24"
  internal_vnet_cidr = "10.9.0.0/16"
  app_subnet_cidr    = "10.9.1.0/24"
  data_subnet_cidr   = "10.9.2.0/24"

  # Stage 07 (PR 07-7a): subnet-app ready for the DR review app's virtual
  # network integration, and its one storage rule - the matter account's
  # read-only secondary in East US (West US's pair).
  app_service_integration = true
  app_storage_outbound    = { name = "AllowStorageSecondaryOutbound", service_tag = "Storage.EastUS" }

  # Showcase S-4a (owner, 2026-10-27): the DR app reads public-showcase in
  # stiaclabevidencecnc, in this region.
  app_evidence_outbound = { name = "AllowEvidenceStorageOutbound", service_tag = "Storage.CanadaCentral" }
}

module "monitoring" {
  source = "../../modules/monitoring"

  archive_storage_account_id = local.archive_storage_account_id

  data_classification = "confidential" # POL-DATA class (owner, 2026-10-08)

  workload_name                 = "iaclab"
  environment                   = "prod"
  location                      = local.location
  location_short                = local.location_short
  resource_group_name           = module.workload.resource_group_name
  flow_log_storage_account_name = "stiaclabflowlogsprodcnc"
  flow_log_retention_days       = 365 # CIS Azure: NSG flow log retention greater than 90 days (owner, 2026-10-06)
  storage_delete_lock           = local.storage_delete_locks
  log_retention_days            = 365 # PCI DSS 10.5.1: 12 months, all instantly searchable (owner, 2026-10-06)
  log_daily_quota_gb            = 1.5

  dmz_vnet      = { id = module.networking.dmz_vnet_id, name = module.networking.dmz_vnet_name }
  internal_vnet = { id = module.networking.internal_vnet_id, name = module.networking.internal_vnet_name }
  nsg_ids       = module.networking.nsg_ids

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

module "secrets" {
  source = "../../modules/secrets"

  archive_storage_account_id = local.archive_storage_account_id

  data_classification = "restricted" # POL-DATA class (owner, 2026-10-08)

  workload_name              = "iaclab"
  environment                = "prod"
  location                   = local.location
  location_short             = local.location_short
  resource_group_name        = module.workload.resource_group_name
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  # R2 DR parity: the same declared list in prod and prod-dr, values from
  # the Azure DevOps variable group (see variable prod_secret_values).
  declared_secrets = jsondecode(file("${path.module}/../prod-secrets.json")).secrets
  secret_values    = var.prod_secret_values

  # A deleted production vault can't be purged early (owner, 2026-10-13).
  # Can never be turned off again.
  purge_protection_enabled = true

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

# The cold DR review app (PR 07-9; design section 10): created only while
# dr_mode is "drill" or "failover", like the database - "off" costs
# nothing. Its own identity (tier 0, shared/cicd-cnc; the same storage role
# as prod's app, and a database user that every restored copy inherits from
# prod's database). Documents come from the matter account's read-only
# secondary in East US (the "-secondary" host; the account's firewall and
# subnet-app's Storage.EastUS rule admit it, PR 07-7). DR_MODE turns
# productions off: a drill writes nothing to storage, and in a failover the
# secondary can't be written. SQL: a drill uses its own alias (never prod's
# clients); a failover uses prod's alias, which the same PR moves here.
# Inbound: the owner's address and the Canada Central agent subnet only.
module "web" {
  count  = local.restore_prod_database ? 1 : 0
  source = "../../modules/web"

  workload_name       = "iaclab"
  environment         = "prod"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  sku_name            = "B1"
  data_classification = "restricted" # client matter documents (POL-DATA)

  user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-cnc" # tier 0 (shared/cicd-cnc)
  integration_subnet_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-internal-prod-cnc/subnets/subnet-app"

  app_settings = {
    STORE           = "azure"
    TOKEN_SOURCE    = "app-service"
    AZURE_CLIENT_ID = "00000000-0000-0000-0000-000000000005" # id-iaclab-review-prod-cnc: not a secret
    SQL_SERVER      = local.dr_mode == "drill" ? "sqlalias-iaclab-drill.database.windows.net" : "sqlalias-iaclab-prod.database.windows.net"
    SQL_DATABASE    = "sqldb-iaclab-prod"
    STORAGE_ACCOUNT = "stiaclabmatterprodwus-secondary"
    DR_MODE         = local.dr_mode
    SHOWCASE        = "on" # as prod (ADR-0015): a failover keeps the showcase
    # Showcase S-4c: Canada Central's own copy (AllowEvidenceStorageOutbound,
    # its Reader role), so a failover keeps the live posture too.
    POSTURE_ACCOUNT   = "stiaclabevidencecnc"
    POSTURE_CONTAINER = "public-showcase"
  }

  # Showcase S-5 (ADR-0015; owner, 2026-10-29): open to anyone. Close the
  # door: false here (docs/operations.md).
  public_access = true

  agent_subnet_id            = local.agent_subnet_by_region[local.location_short]
  admin_ip_address           = var.admin_ip_address
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
  archive_storage_account_id = local.archive_storage_account_id
}

module "database" {
  source = "../../modules/database"

  archive_storage_account_id = local.archive_storage_account_id

  # Stage 08c (owner, 2026-10-10): the SQL admin is a group, and the owner's
  # firewall rule comes from the Library secret ADMIN_IP_ADDRESS.
  sql_admin_group_object_id = "00000000-0000-0000-0000-000000000002" # grp-iaclab-sql-admins
  admin_ip_address          = var.admin_ip_address

  data_classification = "restricted" # POL-DATA class (owner, 2026-10-08)

  workload_name              = "iaclab"
  environment                = "prod"
  location                   = local.location
  location_short             = local.location_short
  resource_group_name        = module.workload.resource_group_name
  app_subnet_id              = module.networking.app_subnet_id
  key_vault_id               = module.secrets.key_vault_id
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  # Prod's fixed address (DNS alias, terraform/shared/sqlalias): the same
  # connection string works before and after a failover.
  connection_address = "sqlalias-iaclab-prod.database.windows.net"

  # No database unless dr_mode is "drill" or "failover" - then it's built
  # by geo-restore from prod's backups (Basic, like prod).
  create_database = local.restore_prod_database
  use_free_offer  = false
  # Long-term backups like prod's, but only while this copy IS prod (a
  # failover): a drill's copy would otherwise leave 12 months of backups
  # of prod's data behind after the drill ends.
  long_term_retention = local.dr_mode == "failover" ? { weekly = "P4W", monthly = "P12M" } : null
  # Same as prod (DR parity); takes effect only with long-term retention,
  # i.e. in a failover (drills create no long-term backups).
  ltr_immutability_mode = "Locked"
  # Geo backups (the module's default), copied to Canada East. Canada
  # East is outside the allowed regions, but so is East US, where prod's
  # geo-backups live - and restoring from those worked (build 57): the
  # backup copies are Microsoft-managed, not resources the region policy
  # checks. They matter here: if Canada Central fails WHILE prod runs on
  # this copy, the outage-time data can still be geo-restored back into
  # West US. The 06c drill proves both halves.
  restore_from_recoverable_database_id = local.restore_prod_database ? local.prod_recoverable_database_id : null

  agent_subnet_id = local.agent_subnet_by_region[local.location_short] # this server's own region (SQL service endpoints don't cross regions; stage 08f)
}

# The drill's own address - never prod's alias, so a drill can't send real
# clients to the drill's copy. Lives only on this server (Canada Central),
# so a normal resource is fine here. No diagnostic setting: an alias has
# no log categories (creating one appears in the Activity Log).
resource "azurerm_mssql_server_dns_alias" "drill" {
  count = local.create_drill_alias ? 1 : 0

  name            = "sqlalias-iaclab-drill"
  mssql_server_id = module.database.sql_server_id
}

# R2: values for terraform/environments/prod-secrets.json, by name. Set by
# the pipeline (TF_VAR_prod_secret_values, built from the Azure DevOps
# variable group vg-iaclab-prod-secrets) on every plan and apply.
# Ephemeral: never stored in state or in the saved plan file.
variable "prod_secret_values" {
  description = "Application secret values for prod-secrets.json (JSON object, name -> value)."
  type        = map(string)
  default     = {}
  ephemeral   = true
  sensitive   = true
}

# The owner's public IPv4 address for the allow-admin-pc SQL firewall rule,
# or "none" for no rule. Set by the pipeline (TF_VAR_admin_ip_address, from
# the Library secret ADMIN_IP_ADDRESS in vg-iaclab-contacts); for a local
# plan, set TF_VAR_admin_ip_address yourself.
variable "admin_ip_address" {
  description = "The owner's IPv4 address for the SQL firewall, or none."
  type        = string
  sensitive   = true
}
