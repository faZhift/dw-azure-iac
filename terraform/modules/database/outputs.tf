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
