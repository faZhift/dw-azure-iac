# Partial configuration: the state location comes from -backend-config
# at `terraform init` (in the pipeline, from the stateCnc* variables in
# azure-pipelines.yml: container tfstate-cnc in stiaclabtfstatecnc,
# Canada Central; key=shared-cicd-cnc.tfstate). Its region's own home, like
# terraform/shared/cnc: a Canada Central outage only pauses resources that are
# down anyway (terraform/shared/state/README.md).
#
# use_azuread_auth: read and write state as the signed-in identity
# (Microsoft Entra ID), not the storage account's shared key.
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
