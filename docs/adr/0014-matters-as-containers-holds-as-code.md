# ADR-0014: Matters as containers, holds as code

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-17 |
| Area | Stage 07, data protection |
| Decided by | System owner |
| Evidence | [Stage 07 design](../design-stage-07-review-platform.md); built by PRs 07-1 to 07-10 |

## Context

Stage 07 builds DW Security Services' mock review platform. An eDiscovery
provider must keep each client's matters apart, keep held data unchanged
for anyone, and prove that a closed matter was destroyed, every copy
included. The owner asked for the design to be secure by default
(2026-10-17).

Facts found in the pre-flight that constrain the choice:

- The pipeline identities can't grant roles, and the tenant forbids app
  registrations.
- The storage firewall stays closed (guardrail G5): a shared access
  signature does not open it.
- A container's encryption scope is fixed when the container is created;
  an account's infrastructure encryption is fixed when the account is.
- A container-level legal hold is an Azure Resource Manager action, and a
  delete lock on an account also blocks deleting its containers.

## Decision

- **One storage container per matter** (`matter-<matter id>`), declared in
  a matter register in the repository; documents and productions live in
  it.
- **One customer-managed key per matter**, in a keys-only Key Vault per
  environment (`kv-iaclab-keys-<env>-wus`, its own resource group, purge
  protection and 90-day retention from creation), used through an
  encryption scope that is the container's only scope, over
  infrastructure encryption. Keys rotate yearly.
- **Legal holds are code:** a hold is placed and released by pull request
  (`setLegalHold` / `clearLegalHold`) on the client's written instruction,
  and Azure enforces it against everyone. The nightly drift run checks
  the holds against the register.
- **Disposition is a pull request** that removes the matter, lifts the
  account's delete lock (so the owner's manual verification is the second
  approval), deletes the container, disables the scope and deletes the
  key (**crypto-shredding**), and purges the matter's database rows. A
  nightly job confirms each step; a destruction certificate records it,
  in two parts: data destroyed (after 7 days), key purged (after 90).
- **No secrets:** the app uses user-assigned identities - created before
  the app, granted in tier 0, one per region so disaster recovery needs
  no new grant. Sessions and production links are random values stored
  hashed. Production links point at the app, which streams the files.
- **Tamper-evident work product:** coding history and audit events in SQL
  ledger tables.

## Consequences

- **Every copy of a destroyed matter becomes unreadable at once** -
  soft-deleted data, the geo-redundant secondary, backups - which no
  deletion alone can prove.
- **A lost key is a lost matter:** keys can't be exported, so deleting one
  by mistake loses that matter (risk R-35). Purge protection keeps a
  deleted key recoverable for 90 days, and keys are deleted only by a
  disposition PR behind the manual verification gate.
- **Disposition is slow by design:** 7 days to the first certificate, 90
  to the second.
- **The app holds no secret,** so there is nothing to rotate, leak or move
  when the secrets vaults are rebuilt.
- **One more tier-0 step per new identity:** each identity's roles are a
  pull request run on the owner's PC.

## Alternatives considered

- **A storage account per matter:** stronger isolation, but each account
  needs its own diagnostic settings, firewall, lock and grants, and
  account names are global; a container with its own key and scope gives
  the separation that matters (owner, 2026-10-17). Rejected.
- **Platform-managed keys only:** no crypto-shredding; a destruction could
  only be shown for the live copy. Rejected.
- **A temporary Key Vault, moved later to the rebuilt secrets vaults:**
  keys can't be copied between vaults, only re-wrapped under new keys;
  keys and secrets are better apart. Rejected.
- **Expiring links to storage (shared access signatures):** they would
  need the storage firewall opened. Rejected.
- **System-assigned identities for the app:** they exist only once the
  app does, and the pipeline can't grant them roles. Rejected.
