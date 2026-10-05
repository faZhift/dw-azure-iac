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
| Diagnostic setting | `diag-to-log-iaclab-dev-wus` | Sends the vault's `AuditEvent` log (who touched which secret, when, from where) to the environment's Log Analytics workspace. |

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
period (7 days here, the minimum) and **reserves its name** meanwhile.
Deleting `kv-iaclab-dev-wus` in the portal and then re-running
Terraform would fail with "name already in use".

Terraform avoids that itself - each environment's `provider` block sets
`purge_soft_delete_on_destroy` (a `terraform destroy` purges the vault
immediately, freeing the name) and `recover_soft_deleted_key_vaults` (a
create that finds a soft-deleted vault of the same name recovers it
instead of failing). The catch-all advice: **delete vaults through
Terraform, not the portal.**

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
| Purge protection | Off (all environments) | On | Once on, it can **never** be turned off, and blocks purging - every teardown would leave the name locked for the retention period. |
| Public network access | On (RBAC still required for every request) | Off, private endpoint only | A private endpoint is a paid resource (roughly $7-8/month each). Revisit in the data stage. |
