# Location values are filled in at `terraform init` time with
# -backend-config (this environment's own state file,
# key=prod-dr.tfstate, in container tfstate-cnc of stiaclabtfstatecnc,
# this chain's home in Canada Central) - see
# terraform/shared/state/README.md.
#
# use_azuread_auth: read and write state as the signed-in identity
# (Microsoft Entra ID), not with the storage account's shared key, so
# every state write is logged with WHO made it. Requires the
# "Storage Blob Data Contributor" role on the tfstate-cnc container, granted
# in terraform/shared/state.
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
