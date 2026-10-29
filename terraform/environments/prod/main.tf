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

# DR PARITY (roadmap R2): environments/prod-dr builds this same environment
# in Canada Central. Make every change here there too, in the same PR -
# Validate runs scripts/check-dr-parity.py, which fails if the two differ
# anywhere except its list of intended differences (ALLOWED).

# Where this environment lives. Every resource name ends in
# location_short, so moving regions is these two lines (plus the
# flow-log storage account name below, which has to be spelled out).
locals {
  location       = "westus"
  location_short = "wus"

  # This region's write-once archive (terraform/modules/archive): every
  # diagnostic setting below also sends its logs there (owner, 2026-10-16).
  archive_storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-${local.location_short}/providers/Microsoft.Storage/storageAccounts/stiaclabarchive${local.location_short}"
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
  dmz_vnet_cidr       = "10.4.0.0/16"
  dmz_subnet_cidr     = "10.4.1.0/24"
  internal_vnet_cidr  = "10.5.0.0/16"
  app_subnet_cidr     = "10.5.1.0/24"
  data_subnet_cidr    = "10.5.2.0/24"

  # Stage 07 (PR 07-7a): subnet-app ready for the review app's virtual
  # network integration, and its one storage rule - the matter account.
  app_service_integration = true
  app_storage_outbound    = { name = "AllowStorageOutbound", service_tag = "Storage.WestUS" }
}

# ---------------------------------------------------------------------
# Prod's SQL private endpoint (stage 07, PR 07-7a; design decision D3):
# the integrated review app reaches the database on a private address in
# subnet-data (nsg-data admits subnet-app on 1433 only - network policies
# are on for private endpoints there). The private DNS zone, linked to the
# internal VNet only, makes the server's name - and the SQL alias, which
# resolves through it - answer with that address inside the VNet.
# Everything else (the pipeline agents, the owner's PC) keeps resolving
# and using the public endpoint and its firewall rules, and so does the
# app's fallback path (allow-subnet-app). Prod only: prod-dr's database
# exists only in a drill or failover and keeps the service endpoint path.
# No log categories on any of the three (design section 12).
# ---------------------------------------------------------------------
resource "azurerm_private_dns_zone" "sql" {
  name                = "privatelink.database.windows.net"
  resource_group_name = module.workload.resource_group_name
  tags = {
    workload            = "iaclab"
    environment         = "prod"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = "internal" # POL-DATA: network plumbing, holds no data itself
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "sql" {
  name                  = "link-vnet-iaclab-internal-prod-wus"
  resource_group_name   = module.workload.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.sql.name
  virtual_network_id    = module.networking.internal_vnet_id
  registration_enabled  = false
  tags = {
    workload            = "iaclab"
    environment         = "prod"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = "internal" # POL-DATA: network plumbing, holds no data itself
  }
}

resource "azurerm_private_endpoint" "sql" {
  name                          = "pe-sql-iaclab-prod-wus"
  location                      = local.location
  resource_group_name           = module.workload.resource_group_name
  subnet_id                     = module.networking.data_subnet_id
  custom_network_interface_name = "nic-pe-sql-iaclab-prod-wus"

  private_service_connection {
    name                           = "psc-sql-iaclab-prod-wus"
    private_connection_resource_id = module.database.sql_server_id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  # Azure writes the endpoint's A record into the zone and keeps it current.
  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.sql.id]
  }

  tags = {
    workload            = "iaclab"
    environment         = "prod"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = "internal" # POL-DATA: network plumbing, holds no data itself
  }
}

# IR-2026-001 (compliance/incidents/2026-10-21-unrecorded-privileged-access.md):
# on 2026-10-21 an ETSU tenant administrator opened this database in the
# Azure portal's Query editor, which added a firewall rule for its own
# address. Terraform doesn't manage that rule, so no plan would ever
# remove it: this deletes it, once. A DELETE of a rule that is already
# gone succeeds, so a rebuilt server is unaffected. The nightly job "SQL
# firewall rules are only Terraform's" now fails on any rule like it.
resource "azapi_resource_action" "remove_query_editor_firewall_rule" {
  type        = "Microsoft.Sql/servers/firewallRules@2021-11-01"
  resource_id = "${module.database.sql_server_id}/firewallRules/QueryEditorClientIPAddress_1792622631325"
  method      = "DELETE"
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
  flow_log_storage_account_name = "stiaclabflowlogsprodwus"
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

# Matter keys (stage 07, PR 07-3; ADR-0014): the keys-only vault. No keys
# yet: the matter storage PRs add one per matter, after tier 0 creates the
# identities and grants the roles (PR 07-4).
module "matter_keys" {
  source = "../../modules/matter-keys"

  archive_storage_account_id = local.archive_storage_account_id

  workload_name              = "iaclab"
  environment                = "prod"
  location                   = local.location
  location_short             = local.location_short
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

# Matter storage (stage 07, PR 07-7b; ADR-0014): prod's matter account with
# the six matters of prod-matters.json - each with its own key, encryption
# scope, container and (all six, owner 2026-10-19) legal hold. Read-access
# geo-redundant (RA-GRS): the DR app reads the secondary in East US.
# IDs as strings, not module outputs: Checkov can't evaluate a module
# output passed into a module, and then resolves none of the call's inputs
# (dry run #20261018.6). The firewall admits the agent subnets and both
# regions' app subnets (their Microsoft.Storage.Global endpoints exist
# since PR 07-7a - Azure Storage refuses a subnet without one).
module "matter_storage" {
  source = "../../modules/matter-storage"

  workload_name       = "iaclab"
  environment         = "prod"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  replication_type    = "RAGRS"

  storage_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-prod-wus" # tier 0 (shared/cicd-wus)
  key_vault_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-keys-prod-wus/providers/Microsoft.KeyVault/vaults/kv-iaclab-keys-prod-wus"
  matters             = jsondecode(file("${path.module}/../prod-matters.json")).matters

  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
  archive_storage_account_id = local.archive_storage_account_id

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids = concat(local.agent_subnet_ids, [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-internal-prod-wus/subnets/subnet-app", # the review app
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-internal-prod-cnc/subnets/subnet-app", # the DR app (reads the secondary)
  ])
  admin_ip_address = var.admin_ip_address
}

# The review app (stage 07, PR 07-8c2; design sections 3, 4 and 8): B1,
# its own user-assigned identity (tier 0; its storage role
# role-iaclab-review-app, #158; its database user by SID, created by the
# pipeline's "Database users for the app (prod)" step), VNet-integrated
# into subnet-app so its only outbound paths are SQL (the private
# endpoint) and the matter account. Inbound: the owner's address and the
# West US agent subnet only (decision D2). No secret in its settings:
# names, and the identity's client ID. Strings, not module outputs
# (Checkov). Prod only until PR 07-9 declares the cold DR app.
module "web" {
  source = "../../modules/web"

  workload_name       = "iaclab"
  environment         = "prod"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  sku_name            = "B1"
  data_classification = "restricted" # client matter documents (POL-DATA)

  user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-wus" # tier 0 (shared/cicd-wus)
  integration_subnet_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Network/virtualNetworks/vnet-iaclab-internal-prod-wus/subnets/subnet-app"

  app_settings = {
    STORE           = "azure"
    TOKEN_SOURCE    = "app-service"
    AZURE_CLIENT_ID = "00000000-0000-0000-0000-000000000006" # id-iaclab-review-prod-wus: not a secret
    # The SQL alias (owner, 2026-10-20): a failover moves the alias, not
    # this setting. Inside the VNet it resolves to the private endpoint.
    SQL_SERVER      = "sqlalias-iaclab-prod.database.windows.net"
    SQL_DATABASE    = "sqldb-iaclab-prod"
    STORAGE_ACCOUNT = "stiaclabmatterprodwus"
    # The showcase (ADR-0015, S-3a): every session a sandbox - real reads,
    # private writes - and the pages marked public. Open to anyone since
    # S-5 (public_access, below).
    SHOWCASE = "on"
    # The live posture and the newest public edition (showcase S-4c): this
    # region's public-showcase container, read with the app's identity
    # (Storage Blob Data Reader on that container alone, tier 0, S-4b).
    POSTURE_ACCOUNT   = "stiaclabevidencewus"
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

  # Basic with geo-redundant backups (about $5/month): the one database
  # that can be geo-restored to another region (stage 06). Changing
  # use_free_offer replaces the database, data included.
  use_free_offer = false

  # Long-term backups (owner, 2026-10-07; GAP-CP-LTR): each week's full
  # backup kept 4 weeks, the first of each month kept 12 months - the
  # 12-month audit horizon. Cents a month at this database's size.
  long_term_retention = { weekly = "P4W", monthly = "P12M" }
  # Write-once long-term backups: Locked (PR 2c, owner 2026-10-25; Unlocked
  # from 2026-10-16 to prove the wiring). ONE-WAY: new backups can't be
  # deleted until they expire, and the server can't be deleted while any
  # exists - see the module.
  ltr_immutability_mode = "Locked"

  # A real FAILBACK sets copy_from_database_id (planned, both regions up)
  # or restore_from_recoverable_database_id (Canada Central down) here -
  # which REPLACES this database. See docs/03-dr-runbook.md; never
  # without it.

  # The failback DRILL: a temporary second database, rebuilt from the
  # Disaster Recovery server's data. Off unless failback_drill says so.
  restore_test_database = local.failback_drill == "off" ? null : {
    name      = "sqldb-iaclab-prod-failback-drill"
    method    = local.failback_drill
    source_id = local.failback_drill == "copy" ? local.dr_database_id : local.dr_recoverable_database_id
  }

  agent_subnet_id = local.agent_subnet_by_region[local.location_short] # this server's own region (SQL service endpoints don't cross regions; stage 08f)
}

locals {
  # THE FAILBACK DRILL, changed only by pull request
  # (docs/03-dr-runbook.md), while prod-dr's dr_mode is "drill" and its
  # copy has existed long enough to have a geo-backup (about an hour):
  #   "off"        - nothing (normal).
  #   "georestore" - build sqldb-iaclab-prod-failback-drill on this server
  #                  by geo-restore from the DR copy's geo-backups (the
  #                  path that works with Canada Central down).
  #   "copy"       - build it as a database copy of the live DR copy (the
  #                  planned-failback path).
  # The pipeline then logs in to it to prove it's usable. Back to "off"
  # deletes it. It never touches sqldb-iaclab-prod.
  failback_drill = "off"

  # DELETE LOCKS on prod's storage (lock-iaclab-cannotdelete), changed
  # only by pull request. false lifts them, for a change that must delete
  # the flow-log account or its diagnostic setting; it can be the same PR
  # as that change (the lock is deleted first). A PR that lifts a lock
  # pauses for the owner's manual verification. Back to true afterwards.
  storage_delete_locks = true

  # The Disaster Recovery copy of prod, as plain ID strings - nothing here
  # contacts Canada Central at plan time.
  dr_database_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Sql/servers/sql-iaclab-prod-cnc/databases/sqldb-iaclab-prod"
  dr_recoverable_database_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Sql/servers/sql-iaclab-prod-cnc/recoverabledatabases/sqldb-iaclab-prod" # "recoverabledatabases" lowercase: the azurerm provider rejects any other spelling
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
