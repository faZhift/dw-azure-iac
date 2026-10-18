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
    # instead of failing. Both only work while purge protection is off -
    # see terraform/modules/secrets/main.tf.
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true

      # Matter keys (stage 07): a destroyed key stays soft-deleted - purge
      # protection forbids an early purge, and the disposition's 90-day
      # wait is the point (crypto-shredding, STD-CRYPTO section 4). And a
      # key created with a deleted key's name must fail, never quietly
      # recover the deleted key: that would un-shred a disposed matter.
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
locals {
  location       = "westus"
  location_short = "wus"
}

module "workload" {
  source = "../../modules/workload"

  workload_name  = "iaclab"
  environment    = "dev"
  location       = local.location
  location_short = local.location_short
}

module "networking" {
  source = "../../modules/networking"

  workload_name       = "iaclab"
  environment         = "dev"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  dmz_vnet_cidr       = "10.0.0.0/16"
  dmz_subnet_cidr     = "10.0.1.0/24"
  internal_vnet_cidr  = "10.1.0.0/16"
  app_subnet_cidr     = "10.1.1.0/24"
  data_subnet_cidr    = "10.1.2.0/24"
}

module "monitoring" {
  source = "../../modules/monitoring"

  data_classification = "internal" # POL-DATA class (owner, 2026-10-08)

  workload_name                 = "iaclab"
  environment                   = "dev"
  location                      = local.location
  location_short                = local.location_short
  resource_group_name           = module.workload.resource_group_name
  flow_log_storage_account_name = "stiaclabflowlogsdevwus"
  flow_log_retention_days       = 7
  log_retention_days            = 30
  log_daily_quota_gb            = 0.5

  dmz_vnet      = { id = module.networking.dmz_vnet_id, name = module.networking.dmz_vnet_name }
  internal_vnet = { id = module.networking.internal_vnet_id, name = module.networking.internal_vnet_name }
  nsg_ids       = module.networking.nsg_ids

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

module "secrets" {
  source = "../../modules/secrets"

  data_classification = "internal" # POL-DATA class (owner, 2026-10-08)

  workload_name              = "iaclab"
  environment                = "dev"
  location                   = local.location
  location_short             = local.location_short
  resource_group_name        = module.workload.resource_group_name
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

# Matter keys (stage 07, PR 07-3; ADR-0014): the keys-only vault. No keys
# yet: the matter storage PRs add one per matter, after tier 0 creates the
# identities and grants the roles (PR 07-4).
module "matter_keys" {
  source = "../../modules/matter-keys"

  workload_name              = "iaclab"
  environment                = "dev"
  location                   = local.location
  location_short             = local.location_short
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address
}

# Matter storage (stage 07, PR 07-5; ADR-0014): dev's matter account with
# the canary matter from dev-matters.json - its key, encryption scope,
# container and legal hold - proving the path before production has any
# matter. Geo-redundant (GRS): dev never needs a readable secondary.
module "matter_storage" {
  source = "../../modules/matter-storage"

  workload_name       = "iaclab"
  environment         = "dev"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  replication_type    = "GRS"

  storage_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-dev-wus" # tier 0 (shared/cicd-wus)
  # A string, not module.matter_keys.key_vault_id: Checkov can't evaluate a
  # module-output reference, and then resolves none of this call's inputs -
  # it flagged the account's Deny firewall as unset (CKV_AZURE_35, dry run
  # #20261018.6). The vault exists since PR 07-3, so no ordering is lost.
  key_vault_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-keys-dev-wus/providers/Microsoft.KeyVault/vaults/kv-iaclab-keys-dev-wus"
  matters      = jsondecode(file("${path.module}/../dev-matters.json")).matters

  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = local.agent_subnet_ids
  admin_ip_address        = var.admin_ip_address

  # PR 07-6c, the canary's disposition: the account's CanNotDelete lock also
  # refuses deleting a container, so it is lifted for this apply - which
  # pauses the dry run and the deploy for the owner's manual verification
  # (the second approval of a destruction). Back to the default (true) in
  # the next PR.
  delete_lock = false
}

module "database" {
  source = "../../modules/database"

  # Stage 08c (owner, 2026-10-10): the SQL admin is a group, and the owner's
  # firewall rule comes from the Library secret ADMIN_IP_ADDRESS.
  sql_admin_group_object_id = "00000000-0000-0000-0000-000000000002" # grp-iaclab-sql-admins
  admin_ip_address          = var.admin_ip_address

  data_classification = "internal" # POL-DATA class (owner, 2026-10-08)

  workload_name              = "iaclab"
  environment                = "dev"
  location                   = local.location
  location_short             = local.location_short
  resource_group_name        = module.workload.resource_group_name
  app_subnet_id              = module.networking.app_subnet_id
  key_vault_id               = module.secrets.key_vault_id
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id

  # Azure SQL free offer: $0, pauses when idle, locally redundant
  # backups only (no geo-restore - rebuilt from code instead). Changing
  # use_free_offer replaces the database, data included.
  use_free_offer = true

  agent_subnet_id = local.agent_subnet_by_region[local.location_short] # this server's own region (SQL service endpoints don't cross regions; stage 08f)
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
