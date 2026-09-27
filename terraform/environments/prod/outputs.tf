output "resource_group_name" {
  value = module.workload.resource_group_name
}

output "resource_group_id" {
  value = module.workload.resource_group_id
}

output "dmz_vnet_name" {
  value = module.networking.dmz_vnet_name
}

output "internal_vnet_name" {
  value = module.networking.internal_vnet_name
}

output "log_analytics_workspace_name" {
  value = module.monitoring.log_analytics_workspace_name
}

output "key_vault_name" {
  value = module.secrets.key_vault_name
}

output "key_vault_uri" {
  value = module.secrets.key_vault_uri
}

output "sql_server_fqdn" {
  value = module.database.sql_server_fqdn
}

output "sql_server_name" {
  value = module.database.sql_server_name
}

output "sql_database_name" {
  value = module.database.sql_database_name
}

# Read by the pipeline after Apply Prod, to decide whether to run the
# failback drill's login check (docs/03-dr-runbook.md).
output "failback_drill" {
  value = local.failback_drill
}

output "failback_drill_database_name" {
  value = module.database.restore_test_database_name == null ? "" : module.database.restore_test_database_name
}
