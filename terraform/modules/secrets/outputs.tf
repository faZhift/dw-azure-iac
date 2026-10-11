output "key_vault_id" {
  value = azurerm_key_vault.this.id

  # The data-plane role that writing secrets needs is granted in tier 0
  # (terraform/shared/identity) - on a fresh build, apply it for the new
  # vault before this environment writes its first secret.
}

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "The vault's address, e.g. https://kv-iaclab-dev-wus.vault.azure.net/ - what an app is configured with."
  value       = azurerm_key_vault.this.vault_uri
}
