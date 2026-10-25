# modules/secrets

One Azure Key Vault per environment: the place per-environment secrets
and settings live, so the same code runs unchanged in dev, test and prod.
When a later stage creates prod's database, Terraform writes prod's
connection string into prod's vault in the same apply - the app just
reads "my connection string" and never knows which environment it's in.

| Resource | Name (dev shown) | Why |
|---|---|---|
| Key Vault | `kv-iaclab-dev-wus` | Standard tier. RBAC (Role-Based Access Control) permission model. |
| Role assignment | (GUID - Globally Unique Identifier - assigned) | Gives whoever runs Terraform the "Key Vault Secrets Officer" role on the vault. |
| Diagnostic setting | `diag-to-log-iaclab-dev-wus` | Sends the vault's `AuditEvent` log (who touched which secret, when, from where) and `AzurePolicyEvaluationDetails` (Azure Policy's verdicts on its secrets; every category on since 2026-10-14) to the environment's Log Analytics workspace. |

## Global uniqueness

A vault's name becomes its public address, `https://<name>.vault.azure.net`,
so it must be unique across **all of Azure**, not just this subscription.
All three names were checked as available before first deploy.

## Two layers of permission

Being **Owner** on the subscription lets you manage the vault - create
it, change settings, delete it. That's the *control plane*. It does
**not** let you read or write the secrets inside - that's the *data
plane*, with its own roles. The role assignment in this module grants
the data-plane role to whoever runs Terraform (you, locally, or the
pipeline, which runs as you). Without it, you'd own a vault you can't
open.

## Soft-delete, and why teardowns won't trip over it

A deleted vault isn't gone: Azure keeps it recoverable for a retention
period (90 days here, the maximum; dev and test 7 until the PR after 3c)
and **reserves its name** meanwhile.
Deleting `kv-iaclab-dev-wus` in the portal and then re-running
Terraform would fail with "name already in use".

Terraform avoids that itself - each environment's `provider` block sets
`purge_soft_delete_on_destroy` (a `terraform destroy` purges the vault
immediately, freeing the name) and `recover_soft_deleted_key_vaults` (a
create that finds a soft-deleted vault of the same name recovers it
instead of failing). The catch-all advice: **delete vaults through
Terraform, not the portal.**

**prod and prod-dr have purge protection on** (owner, 2026-10-13), so
there a destroy can't purge: the vault stays soft-deleted, name reserved,
for the 90-day retention, and Azure removes it after that. A re-create
within the 90 days recovers it with its secrets, which Terraform would then
have to import - production vaults are never meant to be torn down.

## Recreating a vault (`vault_enabled`)

Soft-delete retention is fixed when a vault is created, so moving a vault
from 7 to 90 days means a new vault (PR 3, owner 2026-10-17). With purge
protection on, it can't be done in one step: the old vault, once deleted,
holds its name for its retention, and a create under that name would either
fail or - with the provider's `recover_soft_deleted_key_vaults` - quietly
bring the old 7-day vault back. So:

1. `vault_enabled = false` (and `write_connection_string = false` on the
   database module): the vault, its secrets and its diagnostic setting are
   deleted. Prod and prod-dr set `recover_soft_deleted_key_vaults = false`
   for the duration, so nothing recovers the old vault by accident.
2. Wait until Azure purges it (`az keyvault list-deleted` no longer lists
   it - 7 days for these vaults).
3. `vault_enabled = true` with the new retention; recovery back on.

Done: prod and prod-dr removed 2026-10-17 (PR 134), purged 2026-10-24,
recreated with 90 days in PR 3c; dev and test replaced by the next PR.

**Dev and test need no such steps.** Azure fixes the retention at
creation, but the azurerm provider plans a change to it as an in-place
update, which Azure refuses (PR 3c's first dry run, #20261025.3). So
`terraform_data.soft_delete_retention` holds the retention and the vault
is `replace_triggered_by` it: a new value replaces the vault, purged and
recreated in one apply. Terraform fires the trigger only when it is
*updated*, never when it is created (dry run #20261025.5), so PR 3c
creates it at dev's and test's current 7 days and the next PR moves them
to 90. Only where purge protection is off - with it on
the trigger stays null, so a prod retention change fails at Azure
instead of deleting a vault whose name would then be held for 90 days.

The pipeline's Key Vault role is granted on the resource group, not the
vault (tier 0), so it survives the gap.

## Application secrets (prod and prod-dr)

`declared_secrets` (names and versions) and `secret_values` (ephemeral)
let a root put application secrets in its vault. prod and prod-dr both
pass the same list, `terraform/environments/prod-secrets.json`, so the
disaster recovery vault can never be missing a secret prod has. Each is
written with `value_wo` (write-only): Key Vault gets the value, Terraform's
state and plan never do. dev and test pass nothing. How to add or rotate
one: [docs/01-cicd-setup.md](../../../docs/01-cicd-setup.md), "Application
secrets (prod)".

## Deliberate lab trade-offs

| Setting | Lab value | Real production value | Why the lab differs |
|---|---|---|---|
| Purge protection | On in prod and prod-dr; off in dev and test | On | Once on, it can **never** be turned off, and blocks purging - a dev or test teardown would leave the name locked for the retention period. |
| Soft-delete retention | 90 days in prod and prod-dr (since PR 3c; was 7); dev and test 7 until the next PR | 90 days | Matches production practice once dev and test are replaced. |
| Public network access | On (RBAC still required for every request) | Off, private endpoint only | A private endpoint is a paid resource (roughly $7-8/month each). Revisit in the data stage. |

## Network firewall (stage 08f)

The Key Vault's `network_acls`: `firewall_default_action`, `firewall_subnet_ids`, `admin_ip_address` (stored by Key Vault as a `/32` range). Every request still needs a Microsoft Entra ID identity with a role; the
firewall adds *where* it may come from: the two agent subnets
(`subnet-agents` in `vnet-iaclab-cicd-wus` / `-cnc` - either region's pool
may run any chain), the owner's PC (`ADMIN_IP_ADDRESS`: tier 0 and
break-glass runs) and Azure's trusted services. The default is **Deny**
(stage 08f PR 5, 2026-10-14), after a day of storage and Key Vault logs
showed every real caller is admitted; `Allow` is the emergency switch, by
PR. A plan without a valid `ADMIN_IP_ADDRESS` fails, so the PC is never
shut out silently.
