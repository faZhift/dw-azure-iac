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
