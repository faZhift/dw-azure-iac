# ---------------------------------------------------------------------
# Retiring the North Central US Network Watcher (owner's decision
# 2026-10-08). Azure created NetworkWatcher_northcentralus, in its default
# resource group NetworkWatcherRG, when the first VNets were built there -
# before the move to West US (2026-09-25). Nothing uses that region any
# more, so it's an unmanaged leftover: free, but outside Terraform, outside
# drift detection and untagged.
#
# All changes go through Terraform, so deleting it takes two PRs:
#   1. (this file) import both into this root's state, exactly as they
#      are - no tags or other differences, so the plan shows "2 to import,
#      0 to change" and nothing in Azure changes yet;
#   2. delete this file: Terraform then destroys the watcher, then the
#      empty resource group, through the normal approval gate.
# Kept in shared/wus because this root already owns the West US watcher
# that replaced it.
#
# No diagnostic settings: network watchers and resource groups have no
# log categories; their deletion reaches the Activity Log.
# ---------------------------------------------------------------------

import {
  to = azurerm_resource_group.legacy_network_watcher_ncus
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/NetworkWatcherRG"
}

import {
  to = azurerm_network_watcher.legacy_ncus
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/NetworkWatcherRG/providers/Microsoft.Network/networkWatchers/NetworkWatcher_northcentralus"
}

# Exactly as Azure created them (no tags): an import must not change
# anything, and these are deleted by the next PR anyway.
resource "azurerm_resource_group" "legacy_network_watcher_ncus" {
  name     = "NetworkWatcherRG"
  location = "northcentralus"
}

resource "azurerm_network_watcher" "legacy_ncus" {
  name                = "NetworkWatcher_northcentralus"
  resource_group_name = azurerm_resource_group.legacy_network_watcher_ncus.name
  location            = azurerm_resource_group.legacy_network_watcher_ncus.location
}
