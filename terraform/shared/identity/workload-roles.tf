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
# The pipeline's document-loading role on the matter accounts is at the end
# of this file (role-iaclab-matter-loader), then the review apps'
# (role-iaclab-review-app, PR 07-8a).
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

# ---------------------------------------------------------------------
# The pipeline loads matter documents (owner, 2026-10-18): the synthetic
# documents in app/review/data/matters/<matter>/documents go into each
# matter's container, under documents/, only where not there yet (design
# section 6.1). A custom role - read and create, NO delete and no move,
# like role-iaclab-state-archive-writer: loading never removes anything,
# so the pipeline can never delete a client document, held or not.
# Disposition deletes whole containers through Terraform (control plane,
# behind the lock lift and the owner's manual verification), not blobs.
#
# The condition (Azure attribute-based access control, checked by Azure
# Storage on every request):
#   every operation - only in containers named matter-*, so the
#                     dev/prod flow-log accounts in the same resource
#                     groups stay out of reach;
#   every operation but listing names - only under documents/: the
#                     pipeline can't read or write the app's productions/.
# An overwrite is a write, so the role can't tell it from a create: the
# loader never overwrites, and a legal hold makes Azure refuse it anyway.
#
# Resource-group scope, as for the state and Key Vault grants: the matter
# accounts carry CanNotDelete locks, which would refuse removing a role
# assignment on the account. dev and prod (prod's account follows in PR
# 07-7 - a role can be granted before the account exists, as for the
# Network Watcher groups); each group's only other storage account is its
# flow-log account, which has no matter-* container.
# ---------------------------------------------------------------------
locals {
  matter_resource_groups = {
    dev  = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus"
    prod = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus"
  }

  matter_loaders = {
    for pair in setproduct(keys(local.pipeline_identities), keys(local.matter_resource_groups)) :
    "${pair[0]}-${pair[1]}" => { identity = pair[0], scope = local.matter_resource_groups[pair[1]] }
  }

  blob_create = [
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/write",
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/add/action",
  ]

  only_matter_documents = join("\n", [
    "(",
    " (",
    "  !(ActionMatches{'${local.blob_read}'})",
    join("\n", [for a in local.blob_create : "  AND !(ActionMatches{'${a}'})"]),
    " )",
    " OR",
    " (",
    "  @Resource[Microsoft.Storage/storageAccounts/blobServices/containers:name] StringStartsWith 'matter-'",
    " )",
    ")",
    "AND",
    "(",
    " (",
    "  !(ActionMatches{'${local.blob_read}'} AND NOT SubOperationMatches{'Blob.List'})",
    join("\n", [for a in local.blob_create : "  AND !(ActionMatches{'${a}'})"]),
    " )",
    " OR",
    " (",
    "  ${local.blob_path} StringStartsWith 'documents/'",
    " )",
    ")",
  ])
}

resource "azurerm_role_definition" "matter_loader" {
  name        = "role-iaclab-matter-loader"
  scope       = local.subscription_id
  description = "Read and create blobs - no delete, no move. Assigned to the pipeline identities on the matter accounts' resource groups with a condition: matter-* containers only, documents/ only. Managed in terraform/shared/identity (tier 0)."

  permissions {
    data_actions = concat([local.blob_read], local.blob_create)
  }

  assignable_scopes = [local.subscription_id]
}

resource "azurerm_role_assignment" "pipeline_matter_loader" {
  for_each = local.matter_loaders

  scope              = each.value.scope
  role_definition_id = azurerm_role_definition.matter_loader.role_definition_resource_id
  principal_id       = local.pipeline_identities[each.value.identity]
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.only_matter_documents
}

# ---------------------------------------------------------------------
# The review apps' storage access (stage 07, PR 07-8a; owner 2026-10-19):
# id-iaclab-review-prod-wus (production's app) and id-iaclab-review-prod-cnc
# (the DR app, so a failover needs no new grant) on prod's matter account,
# through prod's resource group (the account's CanNotDelete lock would
# refuse removing an assignment on the account itself).
#
# role-iaclab-review-app: read and create blobs - no delete, no move. The
# app reads documents and writes productions (design section 5.4); it
# never removes either - disposition deletes whole containers through
# Terraform. Its condition:
#   every operation - only in containers named matter-*;
#   creating        - only under productions/: the app can never write
#                     into documents/, the client's originals.
# Reads are not limited by path: a reviewer reads documents/, the
# receiving party's download reads productions/. Which persona may read
# what is the app's ethical wall (section 5.2), on top of this.
#
# One action besides (PR 07-8e, owner 2026-10-23): containers/read, so
# the audit workspace reads each matter container's legal hold live
# (Get Container Properties, over the blob endpoint the app already
# reaches). Metadata only - no blob content, no write. A condition
# applies only to data actions, so this one is not narrowed to matter-*;
# the scope is still prod's resource group.
# ---------------------------------------------------------------------
locals {
  review_apps = {
    "id-iaclab-review-prod-wus" = local.workload_identities["id-iaclab-review-prod-wus"].principal
    "id-iaclab-review-prod-cnc" = local.workload_identities["id-iaclab-review-prod-cnc"].principal
  }

  only_matter_productions = join("\n", [
    "(",
    " (",
    "  !(ActionMatches{'${local.blob_read}'})",
    join("\n", [for a in local.blob_create : "  AND !(ActionMatches{'${a}'})"]),
    " )",
    " OR",
    " (",
    "  @Resource[Microsoft.Storage/storageAccounts/blobServices/containers:name] StringStartsWith 'matter-'",
    " )",
    ")",
    "AND",
    "(",
    " (",
    join("\n", [for i, a in local.blob_create : "  ${i == 0 ? "" : "AND "}!(ActionMatches{'${a}'})"]),
    " )",
    " OR",
    " (",
    "  ${local.blob_path} StringStartsWith 'productions/'",
    " )",
    ")",
  ])
}

resource "azurerm_role_definition" "review_app" {
  name        = "role-iaclab-review-app"
  scope       = local.subscription_id
  description = "Read and create blobs - no delete, no move - and read container properties (legal holds). Assigned to the review apps' identities on prod's resource group, and to the pipeline identities on dev's for the integration tests, with a condition: matter-* containers only, creating only under productions/. Managed in terraform/shared/identity (tier 0)."

  permissions {
    actions      = ["Microsoft.Storage/storageAccounts/blobServices/containers/read"]
    data_actions = concat([local.blob_read], local.blob_create)
  }

  assignable_scopes = [local.subscription_id]
}

resource "azurerm_role_assignment" "review_app" {
  for_each = local.review_apps

  scope              = local.matter_resource_groups.prod
  role_definition_id = azurerm_role_definition.review_app.role_definition_resource_id
  principal_id       = each.value
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.only_matter_productions
}

# The public showcase (S-4b; design docs/design-showcase.md section 8,
# owner 2026-10-27): each review app reads its own region's
# public-showcase container - the public edition of the compliance site
# and the nightly posture - and nothing else in the evidence accounts
# (compliance-evidence holds the unfiltered site, with names). Built-in
# Storage Blob Data Reader: read and list, no write. On the container, not
# the account: the account's CanNotDelete lock means removing a grant
# later lifts the lock first (as for the pipeline's evidence grants).
locals {
  review_app_showcase = {
    "id-iaclab-review-prod-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-wus/providers/Microsoft.Storage/storageAccounts/stiaclabevidencewus/blobServices/default/containers/public-showcase"
    "id-iaclab-review-prod-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabevidencecnc/blobServices/default/containers/public-showcase"
  }
}

resource "azurerm_role_assignment" "review_app_showcase" {
  for_each = local.review_app_showcase

  scope                = each.value
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = local.review_apps[each.key]
  principal_type       = "ServicePrincipal"
}

# The same role, with the same condition, for the pipeline identities on
# dev's resource group (PR 07-8d1, owner 2026-10-21): the integration
# tests build a real production in dev's test matter dw-2026-9002 with
# exactly the rights the app has in prod, so the production write path is
# proven against Azure before prod uses it. A separate, added assignment
# - the loader's (documents/ only) is left as it is, and nothing is
# replaced. Not in prod: there, only the app writes productions.
resource "azurerm_role_assignment" "pipeline_review_app_dev" {
  for_each = local.pipeline_identities

  scope              = local.matter_resource_groups.dev
  role_definition_id = azurerm_role_definition.review_app.role_definition_resource_id
  principal_id       = each.value
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.only_matter_productions
}
