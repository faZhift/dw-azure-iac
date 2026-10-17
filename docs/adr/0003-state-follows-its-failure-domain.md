# ADR-0003: Terraform state follows its failure domain

| | |
|---|---|
| Status | Accepted. Its replication mechanism (object replication) is superseded by [ADR-0013](0013-state-replicas-copied-by-the-pipeline.md), 2026-10-17 |
| Date | 2026-09-30 (resilience phase R1) |
| Area | Resilience |
| Decided by | System owner |
| Evidence | [state README](../../terraform/shared/state/README.md), [break-glass runbook](../02-break-glass.md) |

## Context

Terraform cannot change anything without its state. With every state file
in one storage account, an outage of that one region would freeze changes
everywhere - including the recovery of the regions that are still up.

## Decision

- Each chain keeps its state **in its own region**: West US's roots in West
  US, Canada Central's in Canada Central, the region-less roots in North
  Central US.
- Every state container is **replicated to the other two regions** by
  object replication.
- An outage is declared by pull request (`regions-down.txt`), so changes
  keep flowing to the regions that are up without overriding branch
  policies.
- State is identity-only (no account keys), versioned and protected by
  delete locks; tier-0 state is readable only by the owner (ADR-0006).

## Consequences

- **Any single region can be lost** without blocking changes or recovery
  elsewhere.
- More moving parts: three accounts, replication rules and the outage
  declaration - all Terraform, all tested.
- The migration moved every state file with serial and lineage checks and
  kept the old copies frozen as backups.

## Alternatives considered

- **One state account with geo-redundant storage:** Microsoft-controlled
  failover only, and writes stop until it happens; rejected.
- **Terraform Cloud or another hosted backend:** another supplier and
  another identity to manage, for a problem Azure storage solves; rejected.
