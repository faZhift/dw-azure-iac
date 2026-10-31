terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Kept for the destroy: test's free-offer database was an azapi resource.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# Test is destroyed (wind-down W-4, ADR-0016; owner 2026-10-29): this root
# declares nothing, so Apply Test deletes everything its state still holds -
# the review app and its F1 plan, the SQL server and free database, the Key
# Vault, the flow-log account, the networks and the workspace. The Free
# Linux plan it frees is West US's only one, which prod's app takes next
# (W-5). The providers stay so Terraform can reach what it deletes; the
# pipeline's Plan and Apply Test stages stay until the empty chains are
# removed. The code as it ran is in git (main, 70a0166 and before).
provider "azurerm" {
  # The flow-log account has shared keys off (identity only), so the
  # provider reaches its data plane with Entra ID, not the account key.
  storage_use_azuread = true

  features {
    # destroy purges the vault (test never had purge protection), so its
    # name is freed at once.
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }

    # Traffic Analytics' own resources (NWTA-...) in the resource group are
    # deleted with it, as in every teardown.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

provider "azapi" {}
