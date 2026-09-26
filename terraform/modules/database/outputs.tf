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
  description = "Resource ID of the database, whichever kind (free offer or Basic) this environment has."
  value       = var.use_free_offer ? azapi_resource.database_free[0].id : azurerm_mssql_database.basic[0].id
}
