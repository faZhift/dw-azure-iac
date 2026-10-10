output "pool_name" {
  description = "The agent pool's name in Azure DevOps (the pipeline's `pool: name:`)."
  value       = azurerm_managed_devops_pool.cicd.name
}

output "pipeline_identity_client_id" {
  description = "Client ID the pipeline passes to `az login --identity --client-id` on this pool's agents."
  value       = azurerm_user_assigned_identity.pipeline.client_id
}

output "pipeline_identity_principal_id" {
  description = "Object ID the pipeline identity's role assignments refer to."
  value       = azurerm_user_assigned_identity.pipeline.principal_id
}
