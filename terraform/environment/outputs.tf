output "resource_group_name" {
  description = "Name of the resource group this config created."
  value       = azurerm_resource_group.this.name
}

output "resource_group_id" {
  description = "Resource ID of the resource group this config created."
  value       = azurerm_resource_group.this.id
}
