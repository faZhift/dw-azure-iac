# Shared by every environment (see terraform/environments/*). A module has
# no backend and no provider block of its own - both are inherited from
# whichever environment calls it. This is what guarantees dev/test/prod
# can never structurally diverge: they're all running this exact code.

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.workload_name}-${var.environment}-${var.location_short}"
  location = var.location

  tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
    # POL-DATA class: a resource group is a container; its resources carry
    # their own class (owner, 2026-10-08).
    data_classification = "internal"
  }
}
