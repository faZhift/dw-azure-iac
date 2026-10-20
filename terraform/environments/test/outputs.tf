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

output "sql_database_name" {
  value = module.database.sql_database_name
}

output "review_app_name" {
  description = "The review app (stage 07): the pipeline deploys to it and smoke-tests it."
  value       = module.web.app_name
}

output "review_app_hostname" {
  description = "The review app's default host name (reachable only from the owner's address and the agent subnet)."
  value       = module.web.app_hostname
}
