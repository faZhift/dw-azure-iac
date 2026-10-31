# Stage 07 workload identities in Canada Central (PR 07-4; ADR-0014; owner
# 2026-10-17). User-assigned, created here - in tier 0, as the owner -
# because the pipeline identities can neither create nor attach user-
# assigned identities (role-iaclab-pipeline-deployer excludes
# Microsoft.ManagedIdentity/userAssignedIdentities/write and .../*/action).
# In this regional root, not in shared/identity, for the same reason as the
# pipeline identity above: shared/identity reads no region, so no outage
# ever blocks a permissions change. shared/identity grants their roles by
# object ID string (PR 07-4b), including Managed Identity Operator for the
# pipeline identities on these identities only, so the pipeline can attach
# them to the apps and the matter accounts and to nothing else.
#
# Each lives in the resource group of the environment it serves; that
# environment's root (tier 1) never manages it.
#   id-iaclab-review-prod-cnc  the DR review app (created only in a drill or
#                              failover); exists all the time, so a failover
#                              needs no new grant and no new database user
locals {
  workload_identities = {
    # (id-iaclab-review-prod-cnc went with prod-dr, burn-down BD-A 2026-10-31:
    # it sat, locked, in rg-iaclab-prod-cnc, which Azure would refuse to
    # delete with it there.)
  }
}

resource "azurerm_user_assigned_identity" "workload" {
  for_each = local.workload_identities

  name                = each.key
  resource_group_name = each.value.resource_group
  location            = "canadacentral"

  tags = {
    workload            = "iaclab"
    purpose             = each.value.purpose
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    tier                = "0"
    data_classification = each.value.data_classification # an identity holds no data; what it may reach is restricted
  }
}

# Recreating an identity would change its object ID and break every grant
# and database user made for it. A lock also refuses deleting the role
# assignments scoped to the identity (Managed Identity Operator, 07-4b):
# removing one is a lock-lift PR. Lifted only by PR, which pauses for the
# owner's manual verification.
resource "azurerm_management_lock" "workload_identity" {
  for_each = local.workload_identities

  name       = "lock-iaclab-cannotdelete"
  scope      = azurerm_user_assigned_identity.workload[each.key].id
  lock_level = "CanNotDelete"
  notes      = "Stage 07 workload identity: its object ID holds tier-0 grants (and database users). Lift only by PR (terraform/shared/cicd-cnc)."
}

# For shared/identity's grants (PR 07-4b), copied there as strings.
output "workload_identity_principal_ids" {
  value = { for k, v in azurerm_user_assigned_identity.workload : k => v.principal_id }
}

output "workload_identity_client_ids" {
  value = { for k, v in azurerm_user_assigned_identity.workload : k => v.client_id }
}
