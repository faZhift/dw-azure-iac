# This config CREATES the storage account its own state lives in. The
# first apply (2026-09) used local state; the state was then moved in
# with `terraform init -migrate-state`. See README.md, "Where this
# config's own state lives".
#
# Partial configuration, like every root: the location comes from
# -backend-config at `terraform init` (in the pipeline, from the
# TFSTATE_RG / TFSTATE_SA variables: container tfstate, North Central
# US). This root spans all three regions anyway, so it waits out any
# regional outage. Its key is bootstrap.tfstate - the name it had before
# terraform/bootstrap became terraform/shared/state.
#
# use_azuread_auth: read and write state as the signed-in identity
# (Microsoft Entra ID), not the storage account's shared key.
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
