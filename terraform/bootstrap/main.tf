# Local state, by design — see README.md in this folder.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# No explicit credentials block: the azurerm provider falls back to
# whatever `az` is currently logged in as. That's the whole point — see
# the CI/CD auth explanation in docs/01-cicd-setup.md.
provider "azurerm" {
  features {}
}

# Storage account names must be globally unique across all of Azure, so a
# fixed name would eventually collide with someone else's. This makes it
# unique without you having to pick a number.
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "azurerm_resource_group" "state" {
  name     = "rg-iaclab-tfstate"
  location = "northcentralus"

  tags = {
    workload  = "iaclab"
    purpose   = "terraform-remote-state"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_storage_account" "state" {
  name                = "stiaclabtfstate${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location

  account_tier             = "Standard"
  account_replication_type = "LRS" # local-only redundancy is fine for a lab's state file
  min_tls_version          = "TLS1_2"

  # Blob versioning means an accidental `terraform apply` that corrupts
  # state isn't unrecoverable — previous blob versions are still there.
  blob_properties {
    versioning_enabled = true
  }

  tags = azurerm_resource_group.state.tags
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_name  = azurerm_storage_account.state.name
  container_access_type = "private"
}

output "resource_group_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment."
  value       = azurerm_resource_group.state.name
}

output "storage_account_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment, and set it as the TFSTATE_SA pipeline variable."
  value       = azurerm_storage_account.state.name
}

output "container_name" {
  description = "Pass this to `terraform init -backend-config=` in terraform/environment."
  value       = azurerm_storage_container.tfstate.name
}
