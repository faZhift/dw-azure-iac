output "log_analytics_workspace_id" {
  description = "Resource ID of the workspace - what other modules' diagnostic settings point at."
  value       = azurerm_log_analytics_workspace.this.id
}

output "log_analytics_workspace_name" {
  value = azurerm_log_analytics_workspace.this.name
}

output "flow_log_storage_account_name" {
  value = azurerm_storage_account.flow_logs.name
}
