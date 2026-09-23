# Empty on purpose - see terraform/bootstrap/README.md. Filled in at
# `terraform init` time with -backend-config="key=prod.tfstate" (this
# environment's own state file, same storage account as dev/test).
terraform {
  backend "azurerm" {}
}
