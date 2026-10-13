# Resource provider registrations the subscription needs beyond the ones
# azurerm registers on its own.
#
# An Azure resource provider (Microsoft.Compute, Microsoft.Sql, ...) is the
# service behind a family of resource types. A subscription can only
# create a provider's resources - or even read its quotas - once the
# provider is registered. Registering creates nothing billable; it is the
# subscription opting in to that service.
#
# Why these two (owner, 2026-10-09): moving the pipeline off the owner's PC
# to Managed DevOps Pools - Azure-hosted Azure DevOps agents that exist
# only while a pipeline job runs (scale to zero, pay per minute). Its
# per-subscription quota (vCPUs per VM family per region) can only be read
# after Microsoft.DevOpsInfrastructure is registered, so this is step 1:
# register, then read the quota before designing the pool.
#   - Microsoft.DevOpsInfrastructure: the pools themselves.
#   - Microsoft.DevCenter: every pool belongs to a Dev Center project (a
#     free grouping resource); the pool resource requires one.
# Registering Microsoft.DevOpsInfrastructure also adds Microsoft's
# "DevOpsInfrastructure" service principal to the tenant (a first-party
# app, not an app registration - the tenant's block on creating apps does
# not apply to it).
#
# Neither is in azurerm's automatic registration set (both were still
# NotRegistered on 2026-10-09 although every root runs azurerm with its
# defaults), so managing them here does not conflict with it. Destroying
# one of these resources unregisters the provider, which Azure refuses
# while resources of that provider still exist.
resource "azurerm_resource_provider_registration" "devops_infrastructure" {
  name = "Microsoft.DevOpsInfrastructure"
}

resource "azurerm_resource_provider_registration" "dev_center" {
  name = "Microsoft.DevCenter"
}

# Stage 08f (owner, 2026-10-12): each region's pool runs in its own subnet,
# and every storage account admits only those subnets. The state primary
# is in North Central US and each region's pool must reach every account
# (either pool runs everything during an outage), so the agent subnets use
# the cross-region storage service endpoint, Microsoft.Storage.Global - the
# plain Microsoft.Storage endpoint reaches only the subnet's own region.
# Generally available since 2023, but it began as a preview gated by this
# feature, the azurerm documentation still says it must be registered, and
# Microsoft's documents no longer say either way - it was NotRegistered on
# 2026-10-12. Registering is idempotent and creates nothing billable
# (approval type AutoApproval, so Terraform can manage it); it must exist
# before shared/cicd-wus and shared/cicd-cnc create the subnets.
resource "azurerm_resource_provider_feature_registration" "global_storage_endpoints" {
  name          = "AllowGlobalTagsForStorage"
  provider_name = "Microsoft.Network"
}
