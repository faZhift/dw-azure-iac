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

output "image_definition_id" {
  description = "The golden agent image's definition (stage 08e): Packer publishes versions under it; the pool pins one."
  value       = azurerm_shared_image.agent.id
}

output "vnet_id" {
  description = "The agents' VNet (stage 08f) - its flow log lives beside the region's Network Watcher (shared/wus, shared/cnc)."
  value       = azurerm_virtual_network.agents.id
}

output "agent_subnet_id" {
  description = "The agents' subnet (stage 08f) - the subnet every storage account, Key Vault and SQL server admits."
  value       = azurerm_subnet.agents.id
}
