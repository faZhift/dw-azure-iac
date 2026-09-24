output "dmz_vnet_id" {
  description = "Resource ID of the DMZ (Demilitarized Zone) VNet."
  value       = azurerm_virtual_network.dmz.id
}

output "dmz_vnet_name" {
  value = azurerm_virtual_network.dmz.name
}

output "dmz_subnet_id" {
  value = azurerm_subnet.dmz.id
}

output "internal_vnet_id" {
  description = "Resource ID of the internal VNet (App + Data tiers)."
  value       = azurerm_virtual_network.internal.id
}

output "internal_vnet_name" {
  value = azurerm_virtual_network.internal.name
}

output "app_subnet_id" {
  value = azurerm_subnet.app.id
}

output "data_subnet_id" {
  value = azurerm_subnet.data.id
}

output "nsg_ids" {
  description = "Resource IDs of the three NSGs (Network Security Groups), keyed by tier - consumed by the monitoring module's diagnostic settings."
  value = {
    dmz  = azurerm_network_security_group.dmz.id
    app  = azurerm_network_security_group.app.id
    data = azurerm_network_security_group.data.id
  }
}
