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
| **0** (this root) | The pipeline identities' roles, the custom lock role, the owner's PIM-eligible roles (08c) | **The owner** | Only on the owner's PC agent (`local-pc`), behind the production approval gate |
| **1** (every other root) | Networks, databases, logs, policy, pools | The **pipeline identity** | Managed DevOps Pools (from stage 08d) |

The owner's PC is no longer needed day to day. It becomes a **privileged
access workstation**, used only for the rare change to who-can-do-what.

## What the pipeline identities get

Both identities get identical permissions, because either region's pool
must be able to run any chain during an outage.

| Role | Scope | Why |
|---|---|---|
| Contributor | Subscription | Create, change and delete resources. It **cannot** change permissions, policy or locks |
| Resource Policy Contributor | Subscription | The policy assignments, initiatives and exemptions in `shared/subscription` |
| `role-iaclab-pipeline-locks` (custom: `Microsoft.Authorization/locks/*`) | Subscription | The CanNotDelete locks on state, evidence and flow-log storage |
| Role Based Access Control Administrator, **with a condition** | Subscription | May create or delete only role assignments of the roles in `grantable_role_ids` (today: Storage Blob Data Contributor, for the flow-log identity), and **never for a pipeline identity**. So it cannot grant itself anything, or remove tier-0 grants |
| Storage Blob Data Contributor | The 9 state containers, the 2 evidence containers, the 4 flow-log accounts | Exactly the data scopes the owner's account used before (checked 2026-10-09) |
| Key Vault Secrets Officer | The 4 Key Vaults | Terraform writes connection strings and prod's Library secrets |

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
PC agent as the owner and wait for the production approval. Adding a role
to `grantable_role_ids`, or any new permission for the pipeline, is a
tier-0 change: it needs the owner's explicit approval in the pull request.
