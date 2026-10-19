# terraform/modules/matter-storage

One environment's **matter account** for the review platform (stage 07,
[ADR-0014](../../../docs/adr/0014-matters-as-containers-holds-as-code.md),
[design](../../../docs/design-stage-07-review-platform.md) sections 6 and
7.1). Called by `environments/dev` (PR 07-5: the canary, since disposed)
and `environments/prod` (PR 07-7b: six matters, all under legal hold). Its keys are in the environment's keys-only vault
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
- A hold's tag is the matter ID without hyphens, in capitals. Azure
  stores it in lower case (`dw20269001`), so checks compare without
  regard to case.
- **Checked on every PR and deploy** (`scripts/check-matter-register.py`,
  in Validate's compliance job): no entry removed, no status moved
  backwards. A change to a register alone runs the West US chain (Detect
  Changes), so placing or releasing a hold is a one-file PR.

## Documents and the proof of each hold

The **Matter Documents** stage (after the environment's apply, deploys
only, `scripts/Sync-MatterDocuments.ps1`) runs as the pipeline identity,
whose role `role-iaclab-matter-loader` (tier 0) can read and create blobs
in `matter-*` containers under `documents/` - no delete, no move:

1. **Loads** each live matter's documents
   (`app/review/data/dev/<id>/documents` for dev's canary,
   `app/review/data/matters/<id>/documents` for prod) into
   `documents/<file>` - only files not there yet, each upload checked by
   its MD5 hash. A file already there with other content fails the
   stage: documents are never overwritten.
2. **Proves each hold**: overwrites one held document with its own bytes.
   Azure must refuse it (`BlobImmutableDueToLegalHold`); if it is
   accepted, the hold isn't enforced and the stage fails (nothing
   changed: the bytes were the same).
3. **Checks every hold against the register** - the same check the
   nightly drift run makes (*"Legal holds match the register"*): on, with
   the register's tag, or off. Terraform can't see a hold removed outside
   a PR: `azapi_resource_action` is an action, never read back.
4. **Checks every disposed matter is gone** (below).

## Disposition

A disposition PR (design section 6.4; dev's canary in PR 07-6c):

1. sets the matter's `status` to `disposed` - its hold must already be
   released, by its own PR (a validation refuses a held disposal);
2. sets the calling root's `delete_lock = false`: the account's
   CanNotDelete lock also refuses deleting a container, so it is lifted
   for that apply. **Both the dry run (VerifyLockRemoval) and the deploy
   (VerifyLockDeletion) pause for the owner's manual verification** - the
   second approval of a destruction. The next PR puts the lock back.

Terraform then destroys, in dependency order: the lock, the container
(soft-deleted, restorable for 7 days), the encryption scope - which
Azure can't delete, so the provider **disables** it: nothing encrypted
under it can be read or written again - and the matter's key (soft-
deleted; Azure purges it after 90 days, never earlier: purge protection).
With the scope disabled and the key deleted the matter is
**crypto-shredded**: no copy of its documents - soft-deleted, replicated
to the secondary region, or anywhere else - can be decrypted.

The Matter Documents stage after the apply, and the nightly drift run's
*"Closed matters are gone"* job, check it (`-Mode CheckDisposed`): the
container gone (a soft-deleted one is a warning until Azure removes it),
the scope `Disabled`, the key deleted (only Key Vault's own `KeyNotFound`
answer counts - a refusal fails the check). The matter's database rows
follow with the app (PR 07-8).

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
