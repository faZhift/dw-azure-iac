# Empty on purpose - see terraform/bootstrap/README.md. Filled in at
# `terraform init` time with -backend-config="key=test.tfstate" (this
# environment's own state file, same storage account as dev/prod).
terraform {
  backend "azurerm" {}
}
