# ADR-0005: Key-less, identity-only data access

| | |
|---|---|
| Status | Accepted |
| Date | September 2026 (stage 04d); 2026-10-13 (last keys off, guardrail G4) |
| Area | Security |
| Decided by | System owner |
| Evidence | [cryptography standard](../../compliance/documents/standard-cryptography.md), `terraform/shared/subscription/guardrails.tf` |

## Context

A storage account key or a database password grants full access to whoever
holds it, is easy to leak, and leaves no trace of *who* used it. Logs then
show where a request came from, not which identity made it.

## Decision

- **Shared-key access is off** on every storage account; access is through
  Microsoft Entra ID roles only. A deny guardrail (G4) refuses any storage
  account that allows keys.
- **Azure SQL accepts Entra ID sign-in only**; there are no SQL passwords.
- **Key Vault uses role-based access**; the connection string it holds is
  password-free.
- Every Terraform provider that manages a key-less account sets
  `storage_use_azuread`.

## Consequences

- Every data access is logged with the identity that made it.
- No secret to rotate or leak for data access.
- Some tooling assumes keys; each case was solved with identities rather
  than an exception (for example, NSG flow logs now write without keys).

## Alternatives considered

- **Keys stored in Key Vault and rotated:** still a bearer secret, still
  anonymous in the logs; rejected.
