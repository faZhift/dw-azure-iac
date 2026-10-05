output "storage_account_name" {
  description = "Where the pipeline uploads snapshots and auditor links point."
  value       = azurerm_storage_account.evidence.name
}

output "container_name" {
  value = azurerm_storage_container.evidence.name
}

output "evidence_url" {
  description = "Base URL of the evidence container (private: needs a signed link or an Entra ID identity)."
  value       = "${azurerm_storage_account.evidence.primary_blob_endpoint}${azurerm_storage_container.evidence.name}/"
}
