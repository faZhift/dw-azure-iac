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
# (created by terraform/shared/cicd-wus and cicd-cnc - tier 0 too - module
# agent-pool), so no regional outage blocks it. Changed only through pull
# requests.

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
  # ---- privilege instead of Owner; 2026-10-11: no Contributor, no
  # ---- role-granting).
  #   role-iaclab-pipeline-deployer: Contributor minus the pipeline's own
  #                                  runners and identities (below).
  #   Resource Policy Contributor:   the policy assignments, initiatives and
  #                                  exemptions in shared/subscription.
  #   role-iaclab-pipeline-locks:    the CanNotDelete locks (below).
  # No Role Based Access Control Administrator (removed in stage 08d): since
  # stage 08c no tier-1 code creates a role assignment, so the pipeline has
  # nothing to grant - and an identity that can grant roles could give a
  # resource it planted access to state or secrets. Any future role
  # assignment a tier-1 resource needs is defined here, in tier 0.
  control_plane_roles = ["Resource Policy Contributor"]

  # ---- Data plane: Storage Blob Data Contributor on evidence and flow
  # ---- logs. (Terraform state: pipeline_state below, on the state
  # ---- resource groups, with a condition keeping tier-0 state out.)
  data_scopes = {
    # Compliance evidence: the Publish Evidence stage uploads snapshots.
    "evidence-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-wus/providers/Microsoft.Storage/storageAccounts/stiaclabevidencewus/blobServices/default/containers/compliance-evidence"
    "evidence-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabevidencecnc/blobServices/default/containers/compliance-evidence"
    # The public showcase (S-4b, owner 2026-10-27): Publish Evidence uploads
    # the public edition, the nightly run the posture file. Containers made
    # by S-4a (shared/wus, shared/cnc), so they exist before this grant.
    "showcase-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-wus/providers/Microsoft.Storage/storageAccounts/stiaclabevidencewus/blobServices/default/containers/public-showcase"
    "showcase-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-evidence-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabevidencecnc/blobServices/default/containers/public-showcase"
    # Flow-log accounts: shared keys off, so Terraform's own data-plane calls
    # on them (blob service properties) need a data role (PR #72).
    "flowlogs-dev"     = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsdevwus"
    "flowlogs-prod"    = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsprodwus"
    "flowlogs-prod-dr" = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabflowlogsprodcnc"
    # The agent VNets' flow-log accounts (stage 08f): created by shared/wus
    # and shared/cnc next to each region's Network Watcher, after this
    # grant - so it is on their resource group (a role can't be granted on
    # an account that doesn't exist yet), which holds nothing else with data.
    "flowlogs-cicd-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-networkwatcher-wus"
    "flowlogs-cicd-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-networkwatcher-cnc"
  }

  # Key Vault Secrets Officer: Terraform writes the connection strings and
  # prod's Library secrets (value_wo) into each vault. On the vault's
  # RESOURCE GROUP (PR 3, 2026-10-17), not the vault: a grant on a vault
  # dies with it, and the prod vaults are deleted and recreated (90-day
  # retention). Same reach - each of these groups holds exactly one vault
  # (checked 2026-10-11), as for the owner's eligible role below.
  key_vaults = {
    "kv-dev"     = "${local.subscription_id}/resourceGroups/rg-iaclab-dev-wus"
    "kv-prod"    = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-wus"
    "kv-prod-dr" = "${local.subscription_id}/resourceGroups/rg-iaclab-prod-cnc"
  }

  # Every (identity, role or scope) pair, keyed for stable for_each addresses.
  control_plane = { for p in setproduct(keys(local.pipeline_identities), local.control_plane_roles) : "${p[0]}-${p[1]}" => { identity = p[0], role = p[1] } }
  blob_data     = { for p in setproduct(keys(local.pipeline_identities), keys(local.data_scopes)) : "${p[0]}-${p[1]}" => { identity = p[0], scope = local.data_scopes[p[1]] } }
  vault_data    = { for p in setproduct(keys(local.pipeline_identities), keys(local.key_vaults)) : "${p[0]}-${p[1]}" => { identity = p[0], scope = local.key_vaults[p[1]] } }

  # What role-iaclab-pipeline-deployer takes away from Contributor (owner,
  # 2026-10-11, stage 08d option A): the pipeline's own runners and
  # identities - tier 0's terraform/shared/cicd-<region>. Without this, a
  # hijacked pipeline run (a malicious provider plugin, say) could add a
  # federated credential to its own managed identity - "tokens from this
  # outside system may sign in as me" - and keep its access after the run,
  # with no pull request and no approval; or attach its identity to a
  # resource it creates; or reconfigure the pools it runs on. The pattern
  # pairs: "<type>/write" covers the type itself, "<type>/*/write" its
  # children (e.g. federatedIdentityCredentials).
  deployer_excluded_actions = [
    "Microsoft.ManagedIdentity/userAssignedIdentities/write",
    "Microsoft.ManagedIdentity/userAssignedIdentities/delete",
    "Microsoft.ManagedIdentity/userAssignedIdentities/*/write",  # federated credentials
    "Microsoft.ManagedIdentity/userAssignedIdentities/*/delete", # federated credentials
    "Microsoft.ManagedIdentity/userAssignedIdentities/*/action", # assign (attach to a resource), token revocation
    "Microsoft.DevOpsInfrastructure/*/write",
    "Microsoft.DevOpsInfrastructure/*/delete",
    "Microsoft.DevOpsInfrastructure/*/action",
    "Microsoft.DevCenter/*/write",
    "Microsoft.DevCenter/*/delete",
    "Microsoft.DevCenter/*/action",
  ]
}

# Microsoft's own Contributor definition, read on every plan: the deployer
# role inherits whatever Contributor excludes (today: all permission
# writes, Blueprint assignments, subscription cancel...), so a change
# Microsoft makes to Contributor shows up in this root's plan.
data "azurerm_role_definition" "contributor" {
  name  = "Contributor"
  scope = local.subscription_id
}

# ---- The custom role for resource locks. Contributor excludes every
# ---- Microsoft.Authorization write, which includes locks; the CanNotDelete
# ---- locks on the state, evidence and flow-log accounts are Terraform code.
resource "azurerm_role_definition" "pipeline_locks" {
  name        = "role-iaclab-pipeline-locks"
  scope       = local.subscription_id
  description = "Create, change and remove management locks - the only Microsoft.Authorization permission the iaclab pipeline identities hold. Managed in terraform/shared/identity (tier 0)."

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

# ---- The pipeline identities' resource role: Contributor without the
# ---- pipeline's own runners and identities.
resource "azurerm_role_definition" "pipeline_deployer" {
  name        = "role-iaclab-pipeline-deployer"
  scope       = local.subscription_id
  description = "Contributor, minus writing managed identities (and their federated credentials), Managed DevOps Pools and Dev Centers: the iaclab pipeline may not change who it is or where it runs. Managed in terraform/shared/identity (tier 0)."

  permissions {
    actions     = data.azurerm_role_definition.contributor.permissions[0].actions
    not_actions = distinct(concat(data.azurerm_role_definition.contributor.permissions[0].not_actions, local.deployer_excluded_actions))
  }

  assignable_scopes = [local.subscription_id]
}

resource "azurerm_role_assignment" "pipeline_deployer" {
  for_each = local.pipeline_identities

  scope              = local.subscription_id
  role_definition_id = azurerm_role_definition.pipeline_deployer.role_definition_resource_id
  principal_id       = each.value
  principal_type     = "ServicePrincipal"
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

resource "azurerm_role_assignment" "pipeline_blob_data" {
  for_each = local.blob_data

  scope                = each.value.scope
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------
# Tier-0 state belongs to tier 0 (stage 08g, owner 2026-10-11).
#
# The pipeline identities write every tier-1 state file, which live in the
# same containers as tier 0's (shared/identity, shared/cicd-wus,
# shared/cicd-cnc). Unrestricted, a hijacked pipeline run could read tier
# 0's state, or rewrite it so the owner's next tier-0 apply does something
# unexpected. So both sides get an Azure attribute-based access control
# condition on the blob path:
#   the pipeline identities - every blob operation except listing names
#                             must be on a path that is NOT tier-0 state;
#   the owner (always on)   - every blob operation except listing names
#                             must be on a path that IS tier-0 state; the
#                             rest of the owner's data access is PIM-eligible
#                             (below).
# Listing stays allowed: Terraform lists a container on init, and a name
# reveals nothing. The paths match the state keys in azure-pipelines.yml; a
# new tier-0 root's key must be added here.
#
# Why resource-group scope, not the containers (deploy #20261011.12): the
# state accounts carry CanNotDelete locks, and a lock refuses deleting
# anything beneath it - role assignments included. A role assignment on a
# container could then never be replaced or removed while the lock is on,
# and PIM removes an assignment whenever an activation ends. The locks sit
# on the accounts, so assignments on their resource groups stay manageable.
# Each state resource group holds exactly one storage account (checked
# 2026-10-11), so the access is the same.
# ---------------------------------------------------------------------
locals {
  state_resource_groups = {
    "rg-iaclab-tfstate"     = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate"
    "rg-iaclab-tfstate-wus" = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-wus"
    "rg-iaclab-tfstate-cnc" = "${local.subscription_id}/resourceGroups/rg-iaclab-tfstate-cnc"
  }
  pipeline_state = { for p in setproduct(keys(local.pipeline_identities), keys(local.state_resource_groups)) : "${p[0]}-${p[1]}" => { identity = p[0], scope = local.state_resource_groups[p[1]] } }

  tier0_state_paths = ["shared-identity.tfstate*", "shared-cicd-*"]

  # The blob data actions other than read, per role: each condition names
  # exactly the data actions its role grants. The owner's role is the
  # azurerm state backend's needs; Storage Blob Data Contributor adds move.
  tier0_state_writes = [
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/write",
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/delete",
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/add/action",
  ]
  blob_contributor_writes = concat(local.tier0_state_writes, ["Microsoft.Storage/storageAccounts/blobServices/containers/blobs/move/action"])

  # The clause each condition starts from: true unless the request is a blob
  # operation other than listing names (Microsoft's documented pattern -
  # listing carries no blob path to test).
  blob_read = "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read"
  only_listing = { for role, writes in { pipeline = local.blob_contributor_writes, owner = local.tier0_state_writes } : role => join("\n", concat(
    ["  !(ActionMatches{'${local.blob_read}'} AND NOT SubOperationMatches{'Blob.List'})"],
    [for a in writes : "  AND !(ActionMatches{'${a}'})"],
  )) }
  blob_path = "@Resource[Microsoft.Storage/storageAccounts/blobServices/containers/blobs:path]"

  not_tier0_state = join("\n", [
    "(",
    " (",
    local.only_listing.pipeline,
    " )",
    " OR",
    " (",
    join("\n  AND\n", [for path in local.tier0_state_paths : "  ${local.blob_path} StringNotLike '${path}'"]),
    " )",
    ")",
  ])
  only_tier0_state = join("\n", [
    "(",
    " (",
    local.only_listing.owner,
    " )",
    " OR",
    " (",
    join("\n  OR\n", [for path in local.tier0_state_paths : "  ${local.blob_path} StringLike '${path}'"]),
    " )",
    ")",
  ])
}

resource "azurerm_role_assignment" "pipeline_state" {
  for_each = local.pipeline_state

  scope                = each.value.scope
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = local.not_tier0_state
}

# The owner's standing access to tier-0 state: the blob operations the
# azurerm state backend uses, and nothing else (no Storage Blob Data
# Contributor - its other rights stay PIM-eligible).
resource "azurerm_role_definition" "tier0_state" {
  name        = "role-iaclab-tier0-state"
  scope       = local.subscription_id
  description = "Read and write blobs (Terraform state) - assigned to the owner on the state resource groups with a condition limiting it to tier-0 state files. Managed in terraform/shared/identity (tier 0)."

  permissions {
    data_actions = concat([local.blob_read], local.tier0_state_writes)
  }

  assignable_scopes = [local.subscription_id]
}

resource "azurerm_role_assignment" "owner_tier0_state" {
  for_each = local.state_resource_groups

  scope              = each.value
  role_definition_id = azurerm_role_definition.tier0_state.role_definition_resource_id
  principal_id       = data.azurerm_client_config.current.object_id
  principal_type     = "User"
  condition_version  = "2.0"
  condition          = local.only_tier0_state
}

# ---- Write-once archives (owner, 2026-10-16): after every apply the
# ---- pipeline copies that root's Terraform state into its region's
# ---- archive (terraform/modules/archive), where it can't be changed or
# ---- deleted for 365 days. The writers - both pipeline identities (either
# ---- pool may run any chain during an outage) and the owner (tier-0 runs
# ---- on the PC) - may only CREATE files there: no read (state holds the
# ---- alert recipients and the owner's address), no delete.
locals {
  archive_state_containers = {
    wus  = "${local.subscription_id}/resourceGroups/rg-iaclab-archive-wus/providers/Microsoft.Storage/storageAccounts/stiaclabarchivewus/blobServices/default/containers/tfstate-archive"
    cnc  = "${local.subscription_id}/resourceGroups/rg-iaclab-archive-cnc/providers/Microsoft.Storage/storageAccounts/stiaclabarchivecnc/blobServices/default/containers/tfstate-archive"
    ncus = "${local.subscription_id}/resourceGroups/rg-iaclab-archive-ncus/providers/Microsoft.Storage/storageAccounts/stiaclabarchivencus/blobServices/default/containers/tfstate-archive"
  }

  archive_writers = merge(
    { for p in setproduct(keys(local.pipeline_identities), keys(local.archive_state_containers)) :
    "${p[0]}-${p[1]}" => { principal = local.pipeline_identities[p[0]], type = "ServicePrincipal", scope = local.archive_state_containers[p[1]] } },
    { for k, scope in local.archive_state_containers :
    "owner-${k}" => { principal = data.azurerm_client_config.current.object_id, type = "User", scope = scope } },
  )
}

resource "azurerm_role_definition" "state_archive_writer" {
  name        = "role-iaclab-state-archive-writer"
  scope       = local.subscription_id
  description = "Create blobs only - no read, no delete. Assigned on the write-once archives' tfstate-archive containers to the pipeline identities and the owner, for the state copy after every apply. Managed in terraform/shared/identity (tier 0)."

  permissions {
    data_actions = [
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/write",      # create (an overwrite only adds a version: the old one stays, write-once)
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/add/action", # the block-upload step of a create
    ]
  }

  assignable_scopes = [local.subscription_id]
}

resource "azurerm_role_assignment" "state_archive_writer" {
  for_each = local.archive_writers

  scope              = each.value.scope
  role_definition_id = azurerm_role_definition.state_archive_writer.role_definition_resource_id
  principal_id       = each.value.principal
  principal_type     = each.value.type
}

resource "azurerm_role_assignment" "pipeline_key_vault" {
  for_each = local.vault_data

  scope                = each.value.scope
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.pipeline_identities[each.value.identity]
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------
# The owner's data roles become just-in-time (stage 08g, owner 2026-10-11):
# Privileged Identity Management (PIM) ELIGIBLE assignments. The owner holds
# no standing access to tier-1 state, evidence, flow logs or secrets; when
# needed (break-glass, an investigation, runOnPc) they activate the role in
# the Azure portal for at most 4 hours, giving a reason and passing
# multi-factor authentication. Activation, reason and expiry are recorded in
# the Microsoft Entra audit log. They replace the standing assignments the
# owner held until stage 08g (adopted from tier 1 in stage 08c).
#
# Resource-group scope: an activation ends by deleting a role assignment,
# which a CanNotDelete lock on the storage account would refuse (see "Tier-0
# state belongs to tier 0"). Each resource group holds exactly one storage
# account and at most one Key Vault (checked 2026-10-11), so the access is
# the same as on the resources. It also keeps the eligible Key Vault role
# off the scope of the standing one it replaces.
#
# Microsoft's default policy for these roles requires every eligible
# assignment to expire within a year; the policies below allow permanent
# eligibility (the owner is permanent), so the eligible assignments are
# created after them.
# ---------------------------------------------------------------------
locals {
  role_ids = {
    blob  = "${local.subscription_id}/providers/Microsoft.Authorization/roleDefinitions/ba92f5b4-2d11-453d-a403-e96b0029c9fe" # Storage Blob Data Contributor
    vault = "${local.subscription_id}/providers/Microsoft.Authorization/roleDefinitions/b86a8fe4-44ce-4948-aee5-eccb2c155cd7" # Key Vault Secrets Officer
    keys  = "${local.subscription_id}/providers/Microsoft.Authorization/roleDefinitions/14b46e9e-c2b7-41b4-b07b-48a6ebf60603" # Key Vault Crypto Officer
  }

  # Every resource group holding state, evidence, flow-log storage or a
  # Key Vault - where the owner's standing data roles were until stage 08g.
  blob_resource_groups = [
    "rg-iaclab-tfstate", "rg-iaclab-tfstate-wus", "rg-iaclab-tfstate-cnc", # state
    "rg-iaclab-evidence-wus", "rg-iaclab-evidence-cnc",                    # compliance evidence
    "rg-iaclab-dev-wus", "rg-iaclab-prod-wus", "rg-iaclab-prod-cnc",       # flow logs (test's until wind-down W-4)
    "rg-iaclab-networkwatcher-wus", "rg-iaclab-networkwatcher-cnc",        # agent VNets' flow logs (stage 08f)
  ]
  # Test's group left both lists with wind-down W-4 (ADR-0016): the owner's
  # eligibility went before test was destroyed, in the same run; the
  # pipeline's own grants on test's flow-log account and vault (data_scopes,
  # key_vaults above), which the destroy needed, followed in W-5.
  vault_resource_groups = ["rg-iaclab-dev-wus", "rg-iaclab-prod-wus", "rg-iaclab-prod-cnc"]

  owner_eligible = merge(
    { for rg in local.blob_resource_groups : "blob-${rg}" => { scope = "${local.subscription_id}/resourceGroups/${rg}", role = local.role_ids.blob } },
    { for rg in local.vault_resource_groups : "vault-${rg}" => { scope = "${local.subscription_id}/resourceGroups/${rg}", role = local.role_ids.vault } },
    # The keys-only vaults (stage 07, workload-roles.tf): matter keys, just in time.
    { for env, rg in local.keys_resource_groups : "keys-${env}" => { scope = rg, role = local.role_ids.keys } },
  )
}

# The rules for activating each role at each scope. Without one, Microsoft's
# default applies (up to 8 hours, a reason, no multi-factor authentication).
resource "azurerm_role_management_policy" "owner_eligible" {
  for_each = local.owner_eligible

  scope              = each.value.scope
  role_definition_id = each.value.role

  activation_rules {
    maximum_duration                   = "PT4H"
    require_justification              = true
    require_multifactor_authentication = true
  }

  # Permanent eligibility. Standing (active) assignments come from
  # Terraform role assignments (which don't go through PIM), never from
  # PIM: an active assignment made through PIM must expire, within 180
  # days - Microsoft's default, kept (owner, 2026-10-11). The provider
  # only sends expiration_required when it sees it change, so on a new
  # policy `false` is never sent (PR #96 asked for false and Azure kept
  # true); a change of this value needs checking in the next plan.
  eligible_assignment_rules {
    expiration_required = false
  }
  active_assignment_rules {
    expiration_required = true
    expire_after        = "P180D"
  }
}

resource "azurerm_pim_eligible_role_assignment" "owner" {
  for_each = local.owner_eligible

  scope              = each.value.scope
  role_definition_id = each.value.role
  principal_id       = data.azurerm_client_config.current.object_id
  justification      = "Stage 08g: the owner's data access is just-in-time (terraform/shared/identity, tier 0)."
  # No schedule: eligible permanently, which the policy above allows.

  depends_on = [azurerm_role_management_policy.owner_eligible]
}

# The teardown (owner, 2026-10-31; ADR-0016): every pipeline job runs on the
# owner's PC, signed in as the owner, so the owner's data access is standing
# again - the same roles at the same scopes as the eligibilities above, plus
# the write-once archives' groups (Terraform reads those accounts' blob
# service on every refresh). Without it, every tier-1 root's state read is
# refused (403) on the PC. Ends with the teardown.
resource "azurerm_role_assignment" "owner_teardown" {
  for_each = merge(local.owner_eligible, {
    for rg in ["rg-iaclab-archive-wus", "rg-iaclab-archive-cnc", "rg-iaclab-archive-ncus"] :
    "blob-${rg}" => { scope = "${local.subscription_id}/resourceGroups/${rg}", role = local.role_ids.blob }
  })

  scope              = each.value.scope
  role_definition_id = each.value.role
  principal_id       = data.azurerm_client_config.current.object_id
  description        = "Teardown (2026-10-31): the pipeline runs on the owner's PC as the owner (terraform/shared/identity, tier 0)."
}

# ---------------------------------------------------------------------
# The Managed DevOps Pools service on the agent subnets (stage 08f, owner
# 2026-10-12). To put a pool's agents in our own virtual network, the
# service (the DevOpsInfrastructure service principal) must join the
# delegated subnet and link it to the pool - a "service association link".
# Microsoft's how-to grants Reader plus Network Contributor on the VNet;
# Network Contributor would let the service change anything in it. This
# role holds only the five actions Microsoft lists for that link
# (learn.microsoft.com/azure/devops/managed-devops-pools/configure-networking).
# The cicd roots (tier 0) assign it, with Reader, on their own agent VNet.
# A fixed role_definition_id, so they refer to it as a string: no lookup,
# and no plan that depends on this root having been applied first.
# ---------------------------------------------------------------------

resource "azurerm_role_definition" "mdp_subnet_join" {
  role_definition_id = "00000000-0000-0000-0000-000000000004"
  name               = "role-iaclab-mdp-subnet-join"
  scope              = local.subscription_id
  description        = "Join a delegated subnet and manage its service association link - for the Managed DevOps Pools service (DevOpsInfrastructure) on the iaclab agent VNets. Managed in terraform/shared/identity (tier 0)."

  permissions {
    actions = [
      "Microsoft.Network/virtualNetworks/*/read",
      "Microsoft.Network/virtualNetworks/subnets/join/action",
      "Microsoft.Network/virtualNetworks/subnets/serviceAssociationLinks/validate/action",
      "Microsoft.Network/virtualNetworks/subnets/serviceAssociationLinks/write",
      "Microsoft.Network/virtualNetworks/subnets/serviceAssociationLinks/delete",
    ]
  }

  assignable_scopes = [local.subscription_id]
}

# ---------------------------------------------------------------------
# grp-iaclab-sql-admins (stage 08c, owner 2026-10-10): the Microsoft Entra
# admin of every SQL server. Admin rights go to a group, not a person
# (Microsoft's guidance): changing who is admin is a membership change
# here, reviewed in a pull request, not a server change. Members: the owner
# and both pipeline identities (the pipeline's post-deploy checks sign in to
# SQL). The owner's membership stays standing (stage 08g, checked
# 2026-10-11): PIM for Groups needs a Microsoft Entra admin role (Global or
# Privileged Role Administrator) the owner doesn't hold in this tenant, and
# Microsoft Graph permissions the Azure CLI sign-in can't carry - and the
# disaster-recovery drill's SQL checks run on the PC as the owner until
# stage 08f.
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

# ---------------------------------------------------------------------
# The policy regression alert (owner, 2026-10-14): alert-iaclab-policy-
# noncompliant (terraform/shared/subscription/alerts.tf) asks Azure
# Resource Graph for non-compliant policy states, as its own system-
# assigned identity - and Resource Graph answers only what that identity
# may read. Reader on the subscription: read-only, nothing else (a
# narrower custom role was considered and declined, 2026-10-14: Resource
# Graph shows a policy state only to an identity that can read the
# resource itself). Referred to by object ID - output
# policy_alert_principal_id of terraform/shared/subscription - like the
# pipeline identities. If the rule is ever recreated, its identity is new:
# update this ID in the same pull request.
# ---------------------------------------------------------------------

resource "azurerm_role_assignment" "policy_alert_reader" {
  scope                = local.subscription_id
  role_definition_name = "Reader"
  principal_id         = "00000000-0000-0000-0000-000000000019" # alert-iaclab-policy-noncompliant
  principal_type       = "ServicePrincipal"
}
