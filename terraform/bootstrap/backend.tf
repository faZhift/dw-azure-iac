# This config CREATES the storage account below, and then stores its own
# state inside it. That's allowed because the order is: first apply with
# local state (no backend block), then add this block and run
# `terraform init -migrate-state` to move the state in. See README.md,
# "Where this config's own state lives".
#
# Literal values on purpose: a backend block can't use variables, and
# unlike the environments (which take -backend-config at init), this
# config only ever has one backend.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-iaclab-tfstate"
    storage_account_name = "stiaclabtfstated4zp8b"
    container_name       = "tfstate"
    key                  = "bootstrap.tfstate"

    # Read and write state as the signed-in identity (Microsoft Entra
    # ID), not the storage account's shared key - see the "State access
    # by identity" section of main.tf.
    use_azuread_auth = true
  }
}
