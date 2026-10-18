# terraform/modules/matter-storage

One environment's **matter account** for the review platform (stage 07,
[ADR-0014](../../../docs/adr/0014-matters-as-containers-holds-as-code.md),
[design](../../../docs/design-stage-07-review-platform.md) sections 6 and
7.1). Called by `environments/dev` (PR 07-5) and, from PR 07-7,
`environments/prod`. Its keys are in the environment's keys-only vault
([`matter-keys`](../matter-keys/README.md)).

| Resource | Name (dev) | Notes |
|---|---|---|
| Account key | `key-matter-account` | Azure requires a customer-managed key at account level before a scope may use one; protects only what is outside the matter scopes |
| Storage account | `stiaclabmatterdevwus` | GRS in dev, RA-GRS in prod (the DR app reads the secondary); no shared keys, firewall Deny, infrastructure encryption, 7-day soft delete; identity `id-iaclab-matter-<env>-wus` (tier 0) |
| Per matter | `key-matter-<id>` -> scope `matter<id without hyphens>` -> container `matter-<id>` | The container's only scope, no per-file override; created in that order by references |
| Legal hold | `setLegalHold` / `clearLegalHold` (azapi) | Placed when `legal_hold.on` is true; cleared when it is set to false (the clear action runs on destroy) |
| Diagnostic setting | `diag-to-log-iaclab-<env>-wus` on the blob service | StorageRead, StorageWrite, StorageDelete; prod also to the write-once archive |
| Lock | `lock-iaclab-cannotdelete` | Also refuses deleting containers: a disposition lifts it, behind the owner's manual verification |

## The matter register

`terraform/environments/<env>-matters.json` (owner's rule, 2026-10-18):

- **Entries are never removed.** Status goes `open` -> `closed` ->
  `disposed`; a disposed matter keeps its entry, the record behind its
  destruction certificate, and loses its container, scope and key.
- **A held matter can't be disposed** (a validation fails the plan): the
  hold is released by its own PR first (SOD-07), never as a side effect.
- A hold's tag is the matter ID without hyphens, in capitals.

## Cryptoperiod (STD-CRYPTO section 4)

Every key: RSA 3072, wrap and unwrap only, rotated every 365 days, each
version expiring after 730 days with a notice 30 days before. The first
version's expiry is a fixed date that Terraform then ignores, so a
rotation never shows as drift. The scopes and the account follow the
newest version by themselves (versionless key addresses).

## Provider settings in the calling root

`features { key_vault { purge_soft_deleted_keys_on_destroy = false,
recover_soft_deleted_keys = false } }`: a disposed matter's key stays
soft-deleted until Azure purges it after 90 days (purge protection
forbids an early purge anyway), and a new key can never quietly recover
a deleted one - that would un-shred a disposed matter.
