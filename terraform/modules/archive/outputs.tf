output "storage_account_id" {
  description = "Where this region's diagnostic settings send their second copy (PR 2b)."
  value       = azurerm_storage_account.archive.id
}

output "storage_account_name" {
  value = azurerm_storage_account.archive.name
}

output "tfstate_container_name" {
  description = "Where the pipeline writes a copy of each state file after every apply (PR 2b)."
  value       = azurerm_storage_container.tfstate_archive.name
}
