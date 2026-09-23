# Deliberately empty: a backend block cannot reference variables, only
# literals or values supplied at `terraform init` time via -backend-config.
# See terraform/bootstrap/README.md for the values and why.
terraform {
  backend "azurerm" {}
}
