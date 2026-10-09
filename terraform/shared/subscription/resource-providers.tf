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
