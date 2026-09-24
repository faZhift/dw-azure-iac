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
  features {}
}

module "workload" {
  source = "../../modules/workload"

  workload_name = "iaclab"
  environment   = "dev"
  location      = "northcentralus"
}

module "networking" {
  source = "../../modules/networking"

  workload_name       = "iaclab"
  environment         = "dev"
  location            = "northcentralus"
  resource_group_name = module.workload.resource_group_name
  dmz_vnet_cidr       = "10.0.0.0/16"
  dmz_subnet_cidr     = "10.0.1.0/24"
  internal_vnet_cidr  = "10.1.0.0/16"
  app_subnet_cidr     = "10.1.1.0/24"
  data_subnet_cidr    = "10.1.2.0/24"
}
