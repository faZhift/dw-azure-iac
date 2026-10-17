# terraform/modules/matter-keys

One environment's **keys-only Key Vault**, for the review platform's
customer-managed keys: one
key per matter, used through an encryption scope that is the matter
container's only scope (stage 07, [ADR-0014](../../../docs/adr/0014-matters-as-containers-holds-as-code.md),
[design](../../../docs/design-stage-07-review-platform.md) section 7.1).
Called by `environments/dev` and `environments/prod`. Test has no matter
storage; prod-dr reads prod's matter account through its geo-redundant
secondary, so its keys are prod's vault, which Key Vault itself
replicates to the paired region.

| Resource | Name (prod) | Notes |
|---|---|---|
| Resource group | `rg-iaclab-keys-prod-wus` | Holds only the vault, so the tier-0 key roles on it reach nothing else |
| Key Vault | `kv-iaclab-keys-prod-wus` | RBAC; firewall Deny (agent subnets, the owner's address, trusted services); **purge protection and 90-day retention from creation, in dev too** |
| Diagnostic setting | `diag-to-log-iaclab-prod-wus` | AuditEvent, AzurePolicyEvaluationDetails; prod also to the write-once archive |
| Lock | `lock-iaclab-cannotdelete` | On the vault (`delete_locks`) |

The identity Azure Storage uses to reach the keys,
`id-iaclab-matter-<env>-wus`, is **not** here: the pipeline identities can
neither create nor attach user-assigned identities (their deployer role
excludes `Microsoft.ManagedIdentity/userAssignedIdentities/write` and
`.../*/action`), so it is created in tier 0 with its roles (PR 07-4).

## Why its own vault (owner, 2026-10-17)

- **Keys can't move.** A key never leaves its vault; moving to another
  vault means new keys and re-wrapping. So the keys' home is permanent
  from the start - not a temporary vault waiting for the secrets vaults
  to return (2026-10-24).
- **Keys and secrets apart:** different roles (Crypto Officer vs. Secrets
  Officer), different consequences of a mistake.
- **One vault per resource group:** the secrets vaults' tier-0 grants are
  on their resource groups (they hold exactly one vault each, checked
  2026-10-11); a keys vault there would inherit them.

## Why purge protection in dev too

Azure Storage accepts a customer-managed key only from a vault with purge
protection, so dev can't prove the matter path without it. The price: a
deleted dev keys vault holds its name for 90 days.

## Order with tier 0

1. This module (PR 07-3): the vault and its lock. No keys yet.
2. Tier 0 (PR 07-4): the user-assigned identities with their locks; the
   pipeline identities' **Key Vault Crypto Officer** and the matter
   identity's **Key Vault Crypto Service Encryption User**, both on the
   keys resource group; the owner's Crypto Officer as a just-in-time (PIM)
   eligible role; and **Managed Identity Operator** for the pipeline
   identities on those identities only, so the pipeline can attach them
   to the app and the storage account but mint or use no other.
3. The matter storage PRs (07-5 onwards): a key, an encryption scope and a
   container per matter, in that order.
