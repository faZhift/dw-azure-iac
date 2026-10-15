# ADR-0006: Tier 0 separates deploying from granting access

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-09 to 2026-10-11 (stages 08b, 08d, 08g) |
| Area | Security, identity |
| Decided by | System owner |
| Evidence | `terraform/shared/identity`, [access control policy](../../compliance/documents/policy-access-control.md), the pipeline's Access checks stage |

## Context

A pipeline identity that can grant roles can grant itself anything. One
compromised pull-request run would then own the subscription.

## Decision

- **Tier 0** - the identities' permissions, the build runners and their
  networks - lives in its own Terraform roots, applied only **on the owner's
  PC, as the owner**, after an approval.
- The pipeline identities hold a custom **deployer role**: Contributor minus
  writing managed identities and their federated credentials, attaching
  identities, Managed DevOps Pools and Dev Centers. They hold **no
  role-granting right** at all.
- An **attribute-based access control condition** refuses the pipeline
  every blob operation on tier-0 state.
- The owner's own data roles are **just-in-time** through Privileged
  Identity Management: activated for at most 4 hours, with a reason and
  multi-factor authentication.
- An **Access checks** stage proves these limits from the pipeline's own
  identity on every run: dry runs, deploys and the nightly drift run.

## Consequences

- A hijacked pipeline run cannot change who it is, where it runs, or who
  has access.
- Tier-0 changes need the owner's PC to be on.
- The owner stays a permanent Owner as break-glass, recorded as gap
  GAP-AC-STANDING-OWNER.

## Alternatives considered

- **Contributor plus User Access Administrator for the pipeline:** one
  stolen token owns everything; rejected.
- **Role Based Access Control Administrator with conditions:** used in an
  earlier step, then removed once nothing in tier 1 needed to grant roles.
