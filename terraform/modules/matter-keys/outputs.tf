output "key_vault_id" {
  description = "The keys-only vault: where each matter's key is created (matter storage PRs)."
  value       = azurerm_key_vault.keys.id
}

output "resource_group_id" {
  description = "The keys resource group: the scope of the tier-0 key roles."
  value       = azurerm_resource_group.keys.id
}
