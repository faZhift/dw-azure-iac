output "storage_account_id" {
  description = "The matter account (for its data-plane roles in tier 0)."
  value       = azurerm_storage_account.matter.id
}

output "containers" {
  description = "Matter ID => container name, for every matter whose data exists."
  value       = { for id, c in azurerm_storage_container.matter : id => c.name }
}
