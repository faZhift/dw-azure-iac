# Tier 0: who may change what. The pipeline identities' permissions (and,
# from stage 08c, the owner's just-in-time roles). One of the shared roots -
# see terraform/shared/README.md.
#
# Why its own root (owner, 2026-10-09 - "tier-0 split"): the identity that
# deploys must not be able to change its own permissions, or a malicious
# pull request could grant the pipeline more power (separation of duties,
# NIST 800-53 AC-5). So this root is the ONLY place the pipeline identities'
# roles are defined, and its stages run only on the owner's PC agent, signed
# in as the owner - never on the Managed DevOps Pools, never as the pipeline
# identity. Everything else (tier 1) runs as the pipeline identity, which
# has no right to change anything defined here.
#
# Reads no region: the identities are referred to by object ID strings
# (created by terraform/shared/wus and shared/cnc, module agent-pool), so
# no regional outage blocks it. Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Microsoft Entra ID objects (Microsoft Graph): the SQL admin group.
    # Only tier 0 can do this - it runs as the owner, who may create
    # security groups; the pipeline identities have no Graph permissions.
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}

# No credentials block: the owner's `az login` on the PC agent. This root
# must never run as a pipeline identity (see above) - enforced by the
# precondition on azurerm_role_definition.pipeline_locks.
provider "azurerm" {
  features {}
}

# Who is running this root - always the owner (tier 0).
data "azurerm_client_config" "current" {}
# Same sign-in (the owner's `az login`), for Microsoft Graph.
provider "azuread" {}

locals {
  subscription_id = "/subscriptions/00000000-0000-0000-0000-000000000000"

  # The pipeline identities (id-iaclab-pipeline-<region>), by object
  # (principal) ID - outputs pipeline_identity_principal_id of
  # terraform/shared/wus and shared/cnc. Both get identical permissions:
  # either region's pool must be able to run any chain during an outage.
  pipeline_identities = {
    wus = "00000000-0000-0000-0000-000000000001" # id-iaclab-pipeline-wus
    cnc = "00000000-0000-0000-0000-000000000003" # id-iaclab-pipeline-cnc
  }

  # ---- Control plane, subscription scope (owner, 2026-10-09: least
  # ---- privilege instead of Owner).
  #   Contributor:                   create/change/delete resources; it can't
  #                                  touch permissions, policy or locks.
  #   Resource Policy Contributor:   the policy assignments, initiatives and
  #                                  exemptions in shared/subscription.
  #   role-iaclab-pipeline-locks:    the CanNotDelete locks (below).
  #   Role Based Access Control Administrator, with a CONDITION (below):
  #                                  grant only the roles tier-1 code grants,
  #                                  never to itself.
  control_plane_roles = ["Contributor", "Resource Policy Contributor"]

  # ---- Data plane: exactly the scopes the owner's account uses today
  # ---- (checked 2026-10-09), so the pipeline can do everything it does now.
  # ---- Storage Blob Data Contributor unless noted.
  data_scopes = {
    # Terraform state: each account's tfstate (region-less roots), tfstate-wus
    # and tfstate-cnc (the regional chains' homes and their replicas).
    "state-ncus-tfstate"     = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate/providers/Microsoft.Storage/storageAccounts/stiaclabtfstated4zp8b/blobServices/default/containers/tfstate"
    "state-ncus-tfstate-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate/providers/Microsoft.Storage/storageAccounts/stiaclabtfstated4zp8b/blobServices/default/containers/tfstate-wus"
    "state-ncus-tfstate-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate/providers/Microsoft.Storage/storageAccounts/stiaclabtfstated4zp8b/blobServices/default/containers/tfstate-cnc"
    "state-wus-tfstate"      = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-wus/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatewus/blobServices/default/containers/tfstate"
    "state-wus-tfstate-wus"  = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-wus/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatewus/blobServices/default/containers/tfstate-wus"
    "state-wus-tfstate-cnc"  = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-wus/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatewus/blobServices/default/containers/tfstate-cnc"
    "state-cnc-tfstate"      = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatecnc/blobServices/default/containers/tfstate"
    "state-cnc-tfstate-wus"  = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatecnc/blobServices/default/containers/tfstate-wus"
    "state-cnc-tfstate-cnc"  = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabtfstatecnc/blobServices/default/containers/tfstate-cnc"
    # Compliance evidence: the Publish Evidence stage uploads snapshots.
    "evidence-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-wus/providers/Microsoft.Storage/storageAccounts/stiaclabevidencewus/blobServices/default/containers/compliance-evidence"
    "evidence-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabevidencecnc/blobServices/default/containers/compliance-evidence"
    # Flow-log accounts: shared keys off, so Terraform's own data-plane calls
    # on them (blob service properties) need a data role (PR #72).
    "flowlogs-dev"     = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsdevwus"
    "flowlogs-test"    = "${local.subscription_id}/resourceGroups/rg-iaclab-test-wus/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogstestwus"
    "flowlogs-prod"    = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsprodwus"
    "flowlogs-prod-dr" = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsprodcnc"
  }

  # Key Vault Secrets Officer: Terraform writes the connection strings and
  # prod's Library secrets (value_wo) into each vault.
  key_vaults = {
    "kv-dev"     = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.KeyVault/vaults/kv-iaclab-dev-wus"
    "kv-test"    = "${local.subscription_id}/resourceGroups/rg-iaclab-test-wus/providers/Microsoft.KeyVault/vaults/kv-iaclab-test-wus"
    "kv-prod"    = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.KeyVault/vaults/kv-iaclab-prod-wus"
    "kv-prod-dr" = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.KeyVault/vaults/kv-iaclab-prod-cnc"
  }

  # Every (identity, role or scope) pair, keyed for stable for_each addresses.
  control_plane = { for p in setproduct(keys(local.pipeline_identities), local.control_plane_roles) : "${p[0]}-${p[1]}" => { identity = p[0], role = p[1] } }
  blob_data     = { for p in setproduct(keys(local.pipeline_identities), keys(local.data_scopes)) : "${p[0]}-${p[1]}" => { identity = p[0], scope = local.data_scopes[p[1]] } }
  vault_data    = { for p in setproduct(keys(local.pipeline_identities), keys(local.key_vaults)) : "${p[0]}-${p[1]}" => { identity = p[0], scope = local.key_vaults[p[1]] } }

  # Roles tier-1 code may grant (by role definition GUID): only Storage Blob
  # Data Contributor - the flow-log identity's write access to its account
  # (modules/monitoring). Add a role here only with the owner's approval.
  grantable_role_ids = ["ba92f5b4-2d11-453d-a403-e96b0029c9fe"] # Storage Blob Data Contributor

  # The condition on the pipeline's Role Based Access Control Administrator
  # assignment (Azure attribute-based access control, condition version 2.0).
  # Each half says: "this action isn't being attempted, OR it meets the rule".
  pipeline_ids_csv  = join(", ", values(local.pipeline_identities))
  grantable_ids_csv = join(", ", local.grantable_role_ids)
  rbac_condition = join(" AND ", [
    # Creating an assignment: only a grantable role, and never to a pipeline identity.
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.grantable_ids_csv}} AND @Request[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.pipeline_ids_csv}}))",
    # Deleting an assignment:
    "((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.grantable_ids_csv}} AND @Resource[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.pipeline_ids_csv}}))",
  ])
}

# ---- The custom role for resource locks. Contributor excludes every
# ---- Microsoft.Authorization write, which includes locks; the CanNotDelete
# ---- locks on the state, evidence and flow-log accounts are Terraform code.
resource "azurerm_role_definition" "pipeline_locks" {
  name        = "role-iaclab-pipeline-locks"
  scope       = local.subscription_id
  description = "Create, change and remove management locks - the only Microsoft.Authorization permission the iaclab pipeline identities hold besides their conditional role-granting. Managed in terraform/shared/identity (tier 0)."

  permissions {
    actions = [
      "Microsoft.Authorization/locks/read",
      "Microsoft.Authorization/locks/write",
      "Microsoft.Authorization/locks/delete",
    ]
  }

  assignable_scopes = [local.subscription_id]

  # Tier 0 must never run as a pipeline identity: that would let the
  # deploying identity change its own permissions.
  lifecycle {
    precondition {
      condition     = !contains(values(local.pipeline_identities), data.azurerm_client_config.current.object_id)
      error_message = "terraform/shared/identity is tier 0: it must run as the owner on the PC agent (local-pc), never as a pipeline identity."
    }
  }
}

resource "azurerm_role_assignment" "pipeline_control_plane" {
  for_each = local.control_plane

  scope                = local.subscription_id
  role_definition_name = each.value.role
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "pipeline_locks" {
  for_each = local.pipeline_identities

  scope              = local.subscription_id
  role_definition_id = azurerm_role_definition.pipeline_locks.role_definition_resource_id
  principal_id       = each.value
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "pipeline_rbac_admin" {
  for_each = local.pipeline_identities

  scope                = local.subscription_id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = each.value
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = local.rbac_condition
  description          = "Conditional: may grant only the roles in terraform/shared/identity grantable_role_ids, never to a pipeline identity."
}

resource "azurerm_role_assignment" "pipeline_blob_data" {
  for_each = local.blob_data

  scope                = each.value.scope
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "pipeline_key_vault" {
  for_each = local.vault_data

  scope                = each.value.scope
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------
# The owner's data roles (stage 08c, owner 2026-10-10). Until now each
# tier-1 module granted them to "whoever runs Terraform"; those modules now
# drop them from their state (removed, destroy = false) and this root adopts
# the same assignments, unchanged in Azure (import blocks below). Same scopes
# as the pipeline identities. Stage 08g turns them into PIM-eligible roles
# (activated when needed) once the pipeline no longer runs as the owner.
# ---------------------------------------------------------------------

locals {
  # The existing assignments' IDs (role assignment names are GUIDs), by
  # scope key - so the import changes nothing in Azure.
  owner_assignment_ids = {
    "state-ncus-tfstate"     = "00000000-0000-0000-0000-000000000021"
    "state-ncus-tfstate-wus" = "00000000-0000-0000-0000-000000000022"
    "state-ncus-tfstate-cnc" = "00000000-0000-0000-0000-000000000023"
    "state-wus-tfstate"      = "00000000-0000-0000-0000-000000000024"
    "state-wus-tfstate-wus"  = "00000000-0000-0000-0000-000000000025"
    "state-wus-tfstate-cnc"  = "00000000-0000-0000-0000-000000000026"
    "state-cnc-tfstate"      = "00000000-0000-0000-0000-000000000027"
    "state-cnc-tfstate-wus"  = "00000000-0000-0000-0000-000000000028"
    "state-cnc-tfstate-cnc"  = "00000000-0000-0000-0000-000000000029"
    "evidence-wus"           = "00000000-0000-0000-0000-000000000030"
    "evidence-cnc"           = "00000000-0000-0000-0000-000000000031"
    "flowlogs-dev"           = "00000000-0000-0000-0000-000000000032"
    "flowlogs-test"          = "00000000-0000-0000-0000-000000000033"
    "flowlogs-prod"          = "00000000-0000-0000-0000-000000000034"
    "flowlogs-prod-dr"       = "00000000-0000-0000-0000-000000000035"
    "kv-dev"                 = "00000000-0000-0000-0000-000000000036"
    "kv-test"                = "00000000-0000-0000-0000-000000000037"
    "kv-prod"                = "00000000-0000-0000-0000-000000000038"
    "kv-prod-dr"             = "00000000-0000-0000-0000-000000000039"
  }
}

resource "azurerm_role_assignment" "owner_blob_data" {
  for_each = local.data_scopes

  scope                = each.value
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_role_assignment" "owner_key_vault" {
  for_each = local.key_vaults

  scope                = each.value
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

import {
  for_each = local.data_scopes
  to       = azurerm_role_assignment.owner_blob_data[each.key]
  id       = "${each.value}/providers/Microsoft.Authorization/roleAssignments/${local.owner_assignment_ids[each.key]}"
}

import {
  for_each = local.key_vaults
  to       = azurerm_role_assignment.owner_key_vault[each.key]
  id       = "${each.value}/providers/Microsoft.Authorization/roleAssignments/${local.owner_assignment_ids[each.key]}"
}

# ---------------------------------------------------------------------
# grp-iaclab-sql-admins (stage 08c, owner 2026-10-10): the Microsoft Entra
# admin of every SQL server. Admin rights go to a group, not a person
# (Microsoft's guidance): changing who is admin is a membership change
# here, reviewed in a pull request, not a server change. Members: the owner
# and both pipeline identities (the pipeline's post-deploy checks sign in to
# SQL). From stage 08g the owner's membership becomes PIM-eligible.
# ---------------------------------------------------------------------

data "azuread_client_config" "current" {}

resource "azuread_group" "sql_admins" {
  display_name            = "grp-iaclab-sql-admins"
  description             = "Microsoft Entra admin of the iaclab SQL servers (terraform/modules/database). Managed by terraform/shared/identity (tier 0)."
  security_enabled        = true
  mail_enabled            = false
  assignable_to_role      = false # it only needs SQL rights, no Entra roles
  prevent_duplicate_names = true

  owners  = [data.azuread_client_config.current.object_id]
  members = concat([data.azuread_client_config.current.object_id], values(local.pipeline_identities))
}

output "sql_admin_group_object_id" {
  description = "Object ID of grp-iaclab-sql-admins - the environments' database module takes it (stage 08c)."
  value       = azuread_group.sql_admins.object_id
}
