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
  environment   = "prod"
  location      = "northcentralus"
}
