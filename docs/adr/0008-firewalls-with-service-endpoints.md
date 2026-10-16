# ADR-0008: Firewalls with service endpoints, not private endpoints

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-12 (stage 08f; live 2026-10-14) |
| Area | Network security |
| Decided by | System owner |
| Evidence | [system description](../../compliance/documents/system-description.md), [roadmap stage 08f](../roadmap.md#08--pipeline-agents-managed-devops-pools) |

## Context

Storage accounts, key vaults and SQL servers were reachable from the
internet, protected only by identity. Defence in depth needs a network
boundary as well.

## Decision

- Each pool runs in its own region's virtual network.
- Every storage account, key vault and SQL server **denies by default** and
  admits only the agent subnets (through **service endpoints**), the owner's
  address (a secret in the pipeline library) and trusted Azure services.
- Rolled out in seven steps: rules with the default still Allow, a day of
  logs proving every caller was expected, then Deny - on one state account
  first as a canary, because whether object replication passes a firewall
  was undocumented. It does.

## Consequences

- Data services are no longer reachable from the internet.
- **Known dependency:** if Azure retires default outbound access, the agent
  subnets will need a NAT gateway (about $37 a month per region).

## Alternatives considered

- **Private endpoints:** the strongest option, at about $95 a month for
  this estate - most of the remaining budget; recorded, not chosen.
- **Identity only, no network boundary:** a single control; rejected.
