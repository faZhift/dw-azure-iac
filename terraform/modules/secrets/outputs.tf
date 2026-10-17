output "key_vault_id" {
  description = "null while vault_enabled is false."
  value       = try(azurerm_key_vault.this[0].id, null)

  # The data-plane role that writing secrets needs is granted in tier 0
  # (terraform/shared/identity) - on a fresh build, apply it for the new
  # vault before this environment writes its first secret.
}

output "key_vault_name" {
  value = try(azurerm_key_vault.this[0].name, null)
}

output "key_vault_uri" {
  description = "The vault's address, e.g. https://kv-iaclab-dev-wus.vault.azure.net/ - what an app is configured with."
  value       = try(azurerm_key_vault.this[0].vault_uri, null)
}
