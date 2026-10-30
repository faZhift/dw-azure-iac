# Business continuity and disaster recovery plan

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Objectives

| | Target | Measured |
|---|---|---|
| Recovery time objective (RTO: how long until service is back) | 2 hours (approved by the system owner, 2026-09-28) | Geo-restore about 48 minutes (builds 57 and 69) plus approvals |
| Recovery point objective (RPO: how much data can be lost) | 1 hour (approved by the system owner, 2026-09-28) | Geo-backups lag up to about 1 hour (Microsoft) |

The targets come from the {{link:REC-BIA}}: they fit inside the shortest
maximum tolerable downtime of any Tier 1 process (12 hours, a production
due on a court deadline), and the analysis sets the recovery order.

## 2. Strategy

- **Primary** West US; **pre-staged recovery site** in Canada Central (no
  database until needed, so it costs nothing idle).
- **Data:** geo-redundant backups; geo-restore into Canada Central; failback
  by database copy (planned) or geo-restore (if Canada Central is down).
- **Address:** prod's DNS alias moves with the database, so clients keep the
  same connection string.
- **Secrets:** every application secret is entered once in Azure DevOps and
  written to both prod vaults, so the recovery site never resumes with one
  missing.
- **Control plane:** the pipeline can deploy with any single region down
  without break-glass: each chain keeps its Terraform state in its own
  region, every state container is copied to the other two regions after
  every apply (ADR-0013; checked nightly until 2026-10-29),
  and an outage is declared by PR (`regions-down.txt`) so changes keep
  flowing to the regions that are up.

## 3. Procedures

- Failover, failback and drills: {{link:REF-DR-RUNBOOK}}
- Region, state-storage and Azure DevOps outages: {{link:REF-BREAK-GLASS}}

## 4. Testing

Full drill 2026-09-27/28, all paths passed (see the runbook's drill history).
A drill runs after every significant change to the data layer, and at
least once a year (an objective in {{link:ISMS-SCOPE}}); the owner picks the
date. The next is due by 2027-09-28 - and before client data is loaded in
stage 07, whose data layer is a significant change.

## 5. Related controls

{{control:CP-2}}

{{control:CP-2(8)}}

{{control:CP-4}}

{{control:CP-9}}

{{control:CP-10}}
