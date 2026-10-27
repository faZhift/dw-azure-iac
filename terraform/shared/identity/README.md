# terraform/shared/identity — tier 0: who may change what

One of the shared roots (see [../README.md](../README.md)). It holds the
**pipeline identities' permissions** (stage 08b), the owner's data roles
(stage 08c), just-in-time from stage 08g. Roadmap: stage 08 in
[docs/roadmap.md](../../../docs/roadmap.md).

## Why a separate "tier 0" root (owner, 2026-10-09)

The pipeline deploys as its own managed identities (`id-iaclab-pipeline-wus`
and `-cnc`, created by module [`agent-pool`](../../modules/agent-pool/README.md)).
If those identities could change their **own** permissions, one malicious
pull request could make the pipeline all-powerful. **Separation of duties**
(NIST 800-53 AC-5) says the deployer must not control its own access. So:

| Tier | What | Runs as | Where |
|---|---|---|---|
| **0** (this root, and `shared/cicd-wus` / `cicd-cnc`) | The pipeline identities' roles, the custom roles, the owner's data roles (08c), the SQL admin group; the pools and the identities themselves (08d) | **The owner** | Only on the owner's PC agent (`local-pc`), behind the production approval gate |
| **1** (every other root) | Networks, databases, logs, policy | The **pipeline identity** | Managed DevOps Pools (from stage 08d) |

The owner's PC is no longer needed day to day. It becomes a **privileged
access workstation**, used only for the rare change to who-can-do-what.

## What the pipeline identities get

Both identities get identical permissions, because either region's pool
must be able to run any chain during an outage.

| Role | Scope | Why |
|---|---|---|
| `role-iaclab-pipeline-deployer` (custom, stage 08d) | Subscription | **Contributor minus the pipeline's own runners and identities**: it can't write or delete managed identities or their federated credentials, attach an identity to a resource, or touch Managed DevOps Pools or Dev Centers. Its actions and exclusions start from Microsoft's live Contributor definition (read on every plan), so it also can't change permissions, policy or locks |
| Resource Policy Contributor | Subscription | The policy assignments, initiatives and exemptions in `shared/subscription` |
| `role-iaclab-pipeline-locks` (custom: `Microsoft.Authorization/locks/*`) | Subscription | The CanNotDelete locks on state, evidence and flow-log storage |
| Storage Blob Data Contributor | The 2 evidence containers, the 2 `public-showcase` containers (showcase S-4b: the public edition and the nightly posture), the 4 flow-log accounts; the 2 Network Watcher resource groups (stage 08f) | Exactly the data scopes the owner's account used before (checked 2026-10-09). The agent VNets' flow-log accounts are created in `rg-iaclab-networkwatcher-wus` / `-cnc` after this grant, so it is on the resource group - a role can't be granted on an account that doesn't exist yet |
| Storage Blob Data Contributor, **with a condition** (stage 08g) | The 3 state resource groups (`rg-iaclab-tfstate`, `-wus`, `-cnc`) | Every blob operation except listing names must be on a path that is **not** tier-0 state (`shared-identity.tfstate*`, `shared-cicd-*`): the pipeline can neither read nor rewrite tier 0's state. Replaced the unconditional assignments on the 9 state containers (stage 08g) |
| Key Vault Secrets Officer | The 4 Key Vaults | Terraform writes connection strings and prod's Library secrets |
| Key Vault Crypto Officer (stage 07, `workload-roles.tf`) | The 2 keys resource groups (`rg-iaclab-keys-dev-wus`, `-prod-wus`), each holding only its keys-only vault | Create and rotate the matter keys; delete one only in a disposition PR (purge protection still forbids an early purge) |
| Managed Identity Operator (stage 07) | The 4 stage 07 workload identities **only** | Attach them to the review apps and the matter accounts (the deployer role excludes attaching any identity). No reach the pipeline lacks today: it is already SQL admin and writes the matter documents. The access checks prove on every run it holds this role nowhere else |
| `role-iaclab-matter-loader` (custom, stage 07: read and create blobs - **no delete, no move**), **with a condition** | dev's and prod's resource groups (`rg-iaclab-dev-wus`, `-prod-wus`); prod's matter account follows in PR 07-7 | Load the synthetic matter documents. Only containers named `matter-*` (each group's flow-log account stays out of reach), and every operation but listing names only under `documents/` - never the app's `productions/`. Without delete, the pipeline can't remove a client document even where no legal hold applies. Resource-group scope because the matter accounts' CanNotDelete locks would refuse removing an assignment on the account |

The review apps' identities (stage 07, PR 07-8a; `workload-roles.tf`):

| Role | To | Scope | Why |
|---|---|---|---|
| `role-iaclab-review-app` (custom: read and create blobs - **no delete, no move** - and, from PR 07-8e, read container properties: the audit workspace reads legal holds live), **with a condition** on the blob actions | `id-iaclab-review-prod-wus` (production's app) and `id-iaclab-review-prod-cnc` (the DR app: a failover needs no new grant) | `rg-iaclab-prod-wus` (prod's matter account) | Read documents and productions; **create only under `productions/`** - the client's originals in `documents/` can't be written; `matter-*` containers only. Which persona reads what is the app's ethical wall, on top |
| Storage Blob Data Reader (showcase S-4b, owner 2026-10-27) | `id-iaclab-review-prod-wus`; `id-iaclab-review-prod-cnc` | Its own region's `public-showcase` container only (`stiaclabevidencewus` / `stiaclabevidencecnc`) | Reads the public edition of the compliance site and the nightly posture. Nothing else in the evidence accounts: `compliance-evidence` holds the unfiltered site, with names |
| `role-iaclab-review-app`, the same condition (PR 07-8d1, owner 2026-10-21) | Both pipeline identities | `rg-iaclab-dev-wus` (dev's matter account) only | The integration tests build a real production in dev's test matter `dw-2026-9002` with exactly the app's rights, so the production write path is proven before prod. An added assignment: the loader's (`documents/` only) is unchanged. Not in prod: there only the app writes productions |

No role-granting right: the conditional Role Based Access Control
Administrator assignment of stage 08b was removed in stage 08d. Since 08c
no tier-1 code creates a role assignment, and an identity that can grant
roles could give something it planted access to state or secrets. Any
future role assignment a tier-1 resource needs is defined here.

### Why the deployer role excludes identities and runners (owner, 2026-10-11)

Contributor includes `Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials/write`:
adding a **federated credential** to an identity, a trust rule that lets
tokens from an outside system (a GitHub repository, say) sign in as it. A
hijacked pipeline run - a malicious provider plugin, for example - could
add one to its own identity and keep the pipeline's access after the run,
with no pull request and no approval. It could equally attach its identity
to a virtual machine it creates, or reconfigure the pools it runs on. The
deployer role removes all of these, and the runners live in tier 0
(`shared/cicd-<region>`). A side benefit: the identities never need Azure
DevOps rights, which Microsoft requires only of whoever updates a pool.

## The owner's access (stage 08g)

The owner stays permanent **subscription Owner** (break-glass), which grants
no data access. Their data access is:

| Access | Scope | How |
|---|---|---|
| `role-iaclab-tier0-state` (custom: blob read, write, delete, add), **with a condition** | The 3 state resource groups | **Always on**, but only for tier-0 state paths (`shared-identity.tfstate*`, `shared-cicd-*`), plus listing names. Tier 0 runs as the owner on the PC, so it must never wait for an activation |
| Storage Blob Data Contributor, **PIM-eligible** | The 11 resource groups holding state, evidence and flow-log storage (2 added in stage 08f: the Network Watcher groups, for the agent VNets' flow logs) | **Just-in-time**: activated in the Azure portal (Privileged Identity Management) for up to 4 hours, with a reason and multi-factor authentication |
| Key Vault Secrets Officer, **PIM-eligible** | The 4 resource groups holding the Key Vaults | The same |
| Key Vault Crypto Officer, **PIM-eligible** (stage 07) | The 2 keys resource groups | The same |

Why resource groups, not the storage accounts and vaults: the state,
evidence and production flow-log accounts carry CanNotDelete locks, and a
lock refuses deleting anything beneath it, role assignments included. PIM
ends every activation by deleting an assignment. The locks sit on the
accounts, so assignments on their resource groups stay manageable. Each
resource group holds exactly one storage account and at most one Key Vault
(checked 2026-10-11), so the access is the same.

The activation rules are Terraform too (`azurerm_role_management_policy`,
one per role and resource group): at most 4 hours, a reason, multi-factor
authentication, and permanent eligibility; an *active* assignment made
through PIM must expire within 180 days (standing access comes only from
Terraform role assignments). They replaced the owner's
standing Storage Blob Data Contributor and Key Vault Secrets Officer
assignments (adopted from tier 1 in stage 08c, removed in 08g PR C).

## The stage 07 workload identities (PR 07-4b)

Created by `shared/cicd-wus` and `shared/cicd-cnc` (tier 0, PR 07-4) and
referred to here by object ID string, so this root still reads no region.

| Identity | Role | Scope |
|---|---|---|
| `id-iaclab-matter-dev-wus` | Key Vault Crypto Service Encryption User (read, wrap, unwrap) | `rg-iaclab-keys-dev-wus` |
| `id-iaclab-matter-prod-wus` | Key Vault Crypto Service Encryption User | `rg-iaclab-keys-prod-wus` |
| `id-iaclab-review-prod-wus`, `id-iaclab-review-prod-cnc` | None yet: their storage and database access come with the matter accounts and the app | - |

## The Managed DevOps Pools service (stage 08f)

To run a pool's agents inside our own virtual network, the Managed DevOps
Pools service (the `DevOpsInfrastructure` service principal) must join the
pool's delegated subnet and link it to the pool. Microsoft's how-to grants
it Reader plus **Network Contributor** on the VNet, but Network Contributor
would let the service change anything in that network. Instead:

| Role | Defined | Assigned |
|---|---|---|
| `role-iaclab-mdp-subnet-join` (custom: read the VNet; join a subnet; validate, write and delete its service association link - the five actions Microsoft lists) | Here, with a fixed ID (`152ec6ed-…`), so the cicd roots refer to it as a string | By `shared/cicd-wus` and `shared/cicd-cnc` (tier 0), with Reader, on their own agent VNet only |

## The policy regression alert (2026-10-15)

| Role | Scope | Why |
|---|---|---|
| Reader | Subscription | `alert-iaclab-policy-noncompliant` (in `shared/subscription`) asks Azure Resource Graph, as its own identity, for any resource that is non-compliant and not exempt; Resource Graph answers only what that identity may read. Read-only. If the alert rule is recreated, its identity changes - update the object ID here in the same PR. |

## The SQL admin group (stage 08c)

`grp-iaclab-sql-admins` (Microsoft Entra security group, `azuread` provider)
is the Microsoft Entra admin of every SQL server. Members: the owner and
both pipeline identities; owner: the owner. Only tier 0 can manage it: it
runs as the owner, who may create security groups (tenant setting checked
2026-10-09), while the pipeline identities have no Microsoft Graph
permissions. Output `sql_admin_group_object_id` feeds the environments'
database module.

The owner's membership stays **standing**. PIM for Groups (an eligible
membership) needs the Global Administrator or Privileged Role Administrator
directory role, which the owner doesn't hold in this tenant. It also needs
Microsoft Graph permissions (`PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup`,
`RoleManagementPolicy.ReadWrite.AzureADGroup`) that the Azure CLI sign-in
can't carry (checked 2026-10-11). The disaster-recovery drill's SQL checks
ran on the PC as the owner until stage 08f; since then they run on the
pools, as the pipeline identities (members of the group).

The identities are referred to by **object ID strings**, so planning this
root reads no region, and no regional outage blocks it.

## Changing it

Only through a pull request, like everything else. Its stages run on the
PC agent as the owner and wait for the production approval. Any new
permission for the pipeline, or narrowing `deployer_excluded_actions`, is a
tier-0 change: it needs the owner's explicit approval in the pull request.
