# terraform/shared/identity — tier 0: who may change what

One of the shared roots (see [../README.md](../README.md)). It holds the
**pipeline identities' permissions** (stage 08b), and from stage 08c the
owner's just-in-time roles. Roadmap: stage 08 in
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
| Storage Blob Data Contributor | The 9 state containers, the 2 evidence containers, the 4 flow-log accounts | Exactly the data scopes the owner's account used before (checked 2026-10-09). **On the state containers, with a condition (stage 08g-1):** every blob operation except listing names must be on a path that is not a tier-0 state file (`shared-identity.tfstate`, `shared-cicd-*`) - the pipeline can neither read nor rewrite tier 0's state |
| Key Vault Secrets Officer | The 4 Key Vaults | Terraform writes connection strings and prod's Library secrets |

No role-granting right: the conditional Role Based Access Control
Administrator assignment of stage 08b was removed in stage 08d. Since 08c
no tier-1 code creates a role assignment, and an identity that can grant
roles could give something it planted access to state or secrets. Any
future role assignment (e.g. the flow-log identity's) is defined here.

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

## The SQL admin group (stage 08c)

`grp-iaclab-sql-admins` (Microsoft Entra security group, `azuread` provider)
is the Microsoft Entra admin of every SQL server. Members: the owner and
both pipeline identities; owner: the owner. Only tier 0 can manage it: it
runs as the owner, who may create security groups (tenant setting checked
2026-10-09), while the pipeline identities have no Microsoft Graph
permissions. Output `sql_admin_group_object_id` feeds the environments'
database module.

The identities are referred to by **object ID strings**, so planning this
root reads no region, and no regional outage blocks it.

## Changing it

Only through a pull request, like everything else. Its stages run on the
PC agent as the owner and wait for the production approval. Any new
permission for the pipeline, or narrowing `deployer_excluded_actions`, is a
tier-0 change: it needs the owner's explicit approval in the pull request.
