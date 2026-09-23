# Empty on purpose - see terraform/bootstrap/README.md. Filled in at
# `terraform init` time with -backend-config="key=dev.tfstate" (this
# environment's own state file, same storage account as test/prod).
terraform {
  backend "azurerm" {}
}
