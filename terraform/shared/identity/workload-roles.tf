# ---------------------------------------------------------------------
# Stage 07 workload roles (PR 07-4b; ADR-0014; owner 2026-10-17). The four
# workload identities were created by tier 0's regional roots (PR 07-4,
# terraform/shared/cicd-wus and cicd-cnc, workload-identities.tf) and are
# referred to here by object ID string, so this root still reads no region.
# Their locks keep those IDs valid: an identity can't be recreated.
#
#   - Key Vault Crypto Officer: the pipeline identities, on each keys-only
#     vault's resource group (rg-iaclab-keys-<env>-wus, holding only the
#     vault): create, rotate and - by a disposition PR only - delete matter
#     keys. Purge protection still forbids purging a deleted key early.
#   - Key Vault Crypto Service Encryption User: each matter storage
#     account's identity, on its environment's keys resource group: read,
#     wrap and unwrap only - what Azure Storage needs for customer-managed
#     keys, nothing more.
#   - Managed Identity Operator: the pipeline identities, on these four
#     identities ONLY (their deployer role excludes attaching any
#     identity): attach them to the review apps and the matter accounts.
#     It gives the pipeline no reach it lacks today - it is already SQL
#     admin and writes the matter documents. The pipeline's access checks
#     prove on every run that it holds this role nowhere else.
#   - The owner's Crypto Officer is just-in-time (eligible), with the other
#     data roles below in main.tf.
#
# The storage data roles on the matter accounts follow when those accounts
# exist (matter storage PRs).
# ---------------------------------------------------------------------
locals {
  workload_identities = {
    "id-iaclab-review-prod-wus" = { principal = "00000000-0000-0000-0000-000000000015", id = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-wus" }
    "id-iaclab-review-prod-cnc" = { principal = "00000000-0000-0000-0000-000000000016", id = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-cnc" }
    "id-iaclab-matter-dev-wus"  = { principal = "00000000-0000-0000-0000-000000000017", id = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-dev-wus" }
    "id-iaclab-matter-prod-wus" = { principal = "00000000-0000-0000-0000-000000000018", id = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-prod-wus" }
  }

  # The keys-only vaults' resource groups (terraform/modules/matter-keys).
  keys_resource_groups = {
    dev  = "${local.subscription_id}/resourceGroups/rg-iaclab-keys-dev-wus"
    prod = "${local.subscription_id}/resourceGroups/rg-iaclab-keys-prod-wus"
  }

  pipeline_crypto_officer = {
    for pair in setproduct(keys(local.pipeline_identities), keys(local.keys_resource_groups)) :
    "${pair[0]}-${pair[1]}" => { identity = pair[0], scope = local.keys_resource_groups[pair[1]] }
  }

  matter_key_users = {
    dev  = { principal = local.workload_identities["id-iaclab-matter-dev-wus"].principal, scope = local.keys_resource_groups.dev }
    prod = { principal = local.workload_identities["id-iaclab-matter-prod-wus"].principal, scope = local.keys_resource_groups.prod }
  }

  identity_operators = {
    for pair in setproduct(keys(local.pipeline_identities), keys(local.workload_identities)) :
    "${pair[0]}-${pair[1]}" => { identity = pair[0], scope = local.workload_identities[pair[1]].id }
  }
}

resource "azurerm_role_assignment" "pipeline_crypto_officer" {
  for_each = local.pipeline_crypto_officer

  scope                = each.value.scope
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "matter_key_user" {
  for_each = local.matter_key_users

  scope                = each.value.scope
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = each.value.principal
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "pipeline_identity_operator" {
  for_each = local.identity_operators

  scope                = each.value.scope
  role_definition_name = "Managed Identity Operator"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}
