# Partial configuration: the state location comes from -backend-config
# at `terraform init` (in the pipeline, from the TFSTATE_RG / TFSTATE_SA
# pipeline variables: container tfstate in the North Central US account;
# key=shared-subscription.tfstate). Each chain's state lives in its own
# failure domain, so a North Central US outage only pauses this root
# (terraform/shared/state/README.md).
#
# use_azuread_auth: read and write state as the signed-in identity
# (Microsoft Entra ID), not the storage account's shared key.
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
