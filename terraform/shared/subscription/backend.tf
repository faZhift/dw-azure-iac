# Partial configuration: the state location comes from -backend-config
# at `terraform init` (in the pipeline, from the TFSTATE_RG / TFSTATE_SA
# variables; key=shared-subscription.tfstate), so switching to a state replica
# during a North Central US outage is a variable change.
#
# use_azuread_auth: read and write state as the signed-in identity
# (Microsoft Entra ID), not the storage account's shared key.
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
