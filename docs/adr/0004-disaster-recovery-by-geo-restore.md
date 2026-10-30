# ADR-0004: Disaster recovery by geo-restore behind a DNS alias

| | |
|---|---|
| Status | Accepted |
| Date | 2026-09-26 (design); first full drill 2026-09-27/28 |
| Area | Resilience |
| Decided by | System owner |
| Evidence | [BCDR plan](../../compliance/documents/plan-bcdr.md), [DR runbook](../03-dr-runbook.md), [business impact analysis](../../compliance/documents/business-impact-analysis.md) |

## Context

Production must survive the loss of its region. The subscription may deploy
in only five regions; its databases are small; the budget is $100 a month (corrected 2026-10-29: one $100 credit for 12 months, ADR-0016).

## Decision

- **Backup and restore**, not a running copy: production's database keeps
  geo-redundant backups; Canada Central holds a **pre-staged** copy of the
  production environment with no database until it is needed, so it costs
  nothing idle.
- Failover, failback and drills are each a **pull request that flips one
  switch**.
- Production's database address is a **DNS alias**, moved with the
  database, so clients keep the same connection string.
- **Targets:** recovery within 2 hours, losing at most 1 hour of data -
  confirmed by the business impact analysis, which sets the shortest
  tolerance at 12 hours.

## Consequences

- The first full drill passed in every direction; restoring West US into
  Canada Central took about 48 minutes.
- **Data residency:** Canada Central is the nearest allowed recovery
  region. A US-only client would need US-only primary and recovery
  regions - recorded as gap GAP-CM-RESIDENCY and risk R-07.

## Alternatives considered

- **Active geo-replication or a failover group:** a second database running
  continuously, roughly doubling database cost for a recovery time the
  business does not need; rejected for now.
- **No disaster recovery:** unacceptable for a service with court
  deadlines.
