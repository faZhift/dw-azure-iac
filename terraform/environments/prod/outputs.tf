output "resource_group_name" {
  value = module.workload.resource_group_name
}

output "resource_group_id" {
  value = module.workload.resource_group_id
}

output "review_app_hostname" {
  description = "The public site's default host name."
  value       = module.web.app_hostname
}
