output "key_vault_id" {
  value = azurerm_key_vault.this.id
}

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "The vault's address, e.g. https://kv-iaclab-dev-ncus.vault.azure.net/ - what an app is configured with."
  value       = azurerm_key_vault.this.vault_uri
}
