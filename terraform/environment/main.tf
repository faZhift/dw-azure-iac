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
# this — your PC locally, or the self-hosted agent in CI. See
# docs/01-cicd-setup.md for why.
provider "azurerm" {
  features {}
}

locals {
  resource_group_name = "rg-${var.workload_name}-${var.environment}-ncus"

  common_tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
  }
}

# Deliberately the smallest possible resource: this stage exists to prove
# the whole chain works — fmt/validate in CI, plan on a PR, apply behind
# an approval gate — before any real workload complexity is layered in.
resource "azurerm_resource_group" "this" {
  name     = local.resource_group_name
  location = var.location
  tags     = local.common_tags
}
