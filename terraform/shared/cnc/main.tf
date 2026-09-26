# Canada Central shared infrastructure: the region's Network Watcher,
# used by the pre-staged Disaster Recovery copy of prod
# (environments/prod-dr). One of four "shared" roots - see
# terraform/shared/README.md. Touches only Canada Central.
# Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "network_watcher_cnc" {
  name     = "rg-iaclab-networkwatcher-cnc"
  location = "canadacentral"

  tags = {
    workload  = "iaclab"
    purpose   = "network-watcher"
    managedBy = "terraform-bootstrap"
  }
}

resource "azurerm_network_watcher" "cnc" {
  name                = "NetworkWatcher_canadacentral"
  resource_group_name = azurerm_resource_group.network_watcher_cnc.name
  location            = azurerm_resource_group.network_watcher_cnc.location
  tags                = azurerm_resource_group.network_watcher_cnc.tags
}

# Moved here from the state root (2026-09-27): adopted as-is.
import {
  to = azurerm_resource_group.network_watcher_cnc
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-cnc"
}

import {
  to = azurerm_network_watcher.cnc
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-networkwatcher-cnc/providers/Microsoft.Network/networkWatchers/NetworkWatcher_canadacentral"
}
