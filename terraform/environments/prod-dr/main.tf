terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Kept for the destroy: the free-offer database and the hold actions were azapi resources.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# prod-dr is destroyed (burn-down BD-A, owner 2026-10-31; ADR-0016): this root
# declares nothing, so its apply deletes everything its state still holds.
# The providers stay so Terraform can reach what it deletes. The code as it
# ran is in git (main, cae1dbc and before).
provider "azurerm" {
  # Storage accounts with shared keys off: Entra ID for their data plane.
  storage_use_azuread = true

  features {
    key_vault {
      # Skipped by the provider for a vault with purge protection, which
      # stays soft-deleted (recoverable) for its 90-day retention.
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true

      # Matter keys stay soft-deleted (crypto-shredding: purge protection
      # forbids an early purge) and are never recovered by a new key.
      purge_soft_deleted_keys_on_destroy = false
      recover_soft_deleted_keys          = false
    }

    # Traffic Analytics' own resources (NWTA-...) go with the resource group.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

provider "azapi" {}
