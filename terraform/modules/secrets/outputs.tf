output "key_vault_id" {
  value = azurerm_key_vault.this.id

  # Anything that writes secrets into the vault (the database module's
  # connection string) takes this ID - so it also waits for the
  # data-plane role to exist. Matters on a fresh build (a DR drill, a
  # rebuilt environment), where the vault and the role are created in the
  # same apply.
  depends_on = [azurerm_role_assignment.secrets_officer]
}

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "The vault's address, e.g. https://kv-iaclab-dev-wus.vault.azure.net/ - what an app is configured with."
  value       = azurerm_key_vault.this.vault_uri
}
