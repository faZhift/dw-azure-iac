# ADR-0002: Azure DevOps without app registrations

| | |
|---|---|
| Status | Accepted |
| Date | September 2026 (self-hosted agent); 2026-10-09 (Managed DevOps Pools, stage 08) |
| Area | Delivery, identity |
| Decided by | System owner |
| Evidence | [CI/CD setup](../01-cicd-setup.md), [roadmap stage 08](../roadmap.md#08--pipeline-agents-managed-devops-pools), `terraform/shared/cicd-wus`, `terraform/shared/cicd-cnc` |

## Context

The subscription is an Azure for Students offer inside a university's
Microsoft Entra ID tenant, which sets `allowedToCreateApps: false`. That
rules out both usual ways a pipeline signs in to Azure: OpenID Connect
federation and a service principal with a secret both need an app
registration.

## Decision

1. **First:** a self-hosted Azure DevOps agent on the owner's PC, signed in
   with the owner's own `az login` - no app registration involved.
2. **Then (stage 08):** **Managed DevOps Pools** - Azure creates a virtual
   machine for each pipeline job and deletes it afterwards - one pool per
   region, each signing in with its **own user-assigned managed identity**.
   Managed identities are created by Azure itself, so the tenant's rule
   does not block them. The PC agent stays registered, switched off, as
   break-glass; tier-0 changes still run there as the owner (ADR-0006).

## Consequences

- The pipeline no longer depends on one PC being switched on, and costs
  nothing when idle (about $5 to $8 a month at today's volume).
- The subscription's quota offered only ARM64 virtual machines, so the
  toolchain had to be built for ARM64 (ADR-0007).
- A regional outage moves the pipeline to the other region's pool.

## Alternatives considered

- **GitHub Actions or Azure DevOps with OpenID Connect federation:** needs
  an app registration; blocked by the tenant.
- **Microsoft-hosted agents:** need a service connection, which needs an
  app registration; blocked.
- **An always-on virtual machine agent:** works, but pays around the clock
  for a pipeline that runs a few hours a week.
