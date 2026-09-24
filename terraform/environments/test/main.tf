terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# No explicit credentials: relies on `az login` on whichever machine runs
# this - your PC locally, or the self-hosted agent in CI. See
# docs/01-cicd-setup.md for why.
provider "azurerm" {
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
    }
  }
}

module "workload" {
  source = "../../modules/workload"

  workload_name = "iaclab"
  environment   = "test"
  location      = "northcentralus"
}

module "networking" {
  source = "../../modules/networking"

  workload_name       = "iaclab"
  environment         = "test"
  location            = "northcentralus"
  resource_group_name = module.workload.resource_group_name
  dmz_vnet_cidr       = "10.2.0.0/16"
  dmz_subnet_cidr     = "10.2.1.0/24"
  internal_vnet_cidr  = "10.3.0.0/16"
  app_subnet_cidr     = "10.3.1.0/24"
  data_subnet_cidr    = "10.3.2.0/24"
}

module "monitoring" {
  source = "../../modules/monitoring"

  workload_name                 = "iaclab"
  environment                   = "test"
  location                      = "northcentralus"
  resource_group_name           = module.workload.resource_group_name
  flow_log_storage_account_name = "stiaclabflowlogstestncus"
  flow_log_retention_days       = 7

  vnets = {
    dmz      = { id = module.networking.dmz_vnet_id, name = module.networking.dmz_vnet_name }
    internal = { id = module.networking.internal_vnet_id, name = module.networking.internal_vnet_name }
  }
  nsg_ids = module.networking.nsg_ids
}

module "secrets" {
  source = "../../modules/secrets"

  workload_name              = "iaclab"
  environment                = "test"
  location                   = "northcentralus"
  resource_group_name        = module.workload.resource_group_name
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
}
