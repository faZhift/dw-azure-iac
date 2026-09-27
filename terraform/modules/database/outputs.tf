output "sql_server_id" {
  value = azurerm_mssql_server.this.id
}

output "sql_server_name" {
  value = azurerm_mssql_server.this.name
}

output "sql_server_fqdn" {
  description = "The server's address, e.g. sql-iaclab-dev-wus.database.windows.net - what SSMS or sqlcmd connects to."
  value       = azurerm_mssql_server.this.fully_qualified_domain_name
}

output "sql_database_name" {
  value = local.database_name
}

output "sql_database_id" {
  description = "Resource ID of the database, whichever kind (free offer or Basic) this environment has; null when create_database = false."
  value       = local.database_id
}

output "restore_test_database_name" {
  description = "The failback drill's temporary database, or null when there isn't one."
  value       = var.restore_test_database == null ? null : azurerm_mssql_database.restore_test[0].name
}
