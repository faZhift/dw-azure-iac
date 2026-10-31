# Business impact analysis

> **Status: approved** by the system owner, 2026-10-15. Repeated every year and whenever a service, a client commitment or the platform changes significantly; changed only through pull requests.

The business impact analysis (BIA) asks, for each thing the company does:
how bad does it get, how fast, if it stops? The answers set the recovery
targets in {{link:PLAN-BCDR}}, the recovery order, and which assets and
suppliers matter most. The company and its figures are simulated planning
assumptions approved by the owner ({{link:STMT-REAL-SIMULATED}}); the
platform targets they produce are real and tested.

## 1. Method

- **Impact over time.** Each process is scored on the impact scale of
  {{link:RISK-METHOD}} (1 negligible to 5 severe) after 4 hours, 1 day,
  3 days and 1 week of disruption, considering legal consequences (court
  deadlines, sanctions, broken holds), client trust and contracts,
  regulatory duties and money.
- **Maximum tolerable downtime (MTD):** the longest disruption the company
  can tolerate - the last checkpoint before the score reaches 4 (major), or
  a shorter limit set by a commitment: a court deadline, a client agreement,
  or a Tier 1 process that depends on it.
- **Recovery time objective (RTO):** how quickly the process must be back.
  Always shorter than its MTD, leaving time to decide, recover and verify.
- **Recovery point objective (RPO):** how much recent data may be lost.
- **Integrity-critical** processes have a separate rule: their data must
  never be lost or altered, however long the outage.

| Tier | Meaning |
|---|---|
| Tier 1 | MTD of 1 day or less, or integrity-critical |
| Tier 2 | MTD up to 3 days |
| Tier 3 | MTD up to 1 week |
| Tier 4 | MTD longer than 1 week |

## 2. Processes

| Process | Department | Impact at 4 h / 1 d / 3 d / 1 w | MTD | RTO | RPO | Tier |
|---|---|---|---|---|---|---|
| Production due to a court on a deadline | Hosting and review | 3 / 5 / 5 / 5 | 12 hours on a deadline day | 2 hours | Completed productions: none (stored write-once with hashes); work in progress: 1 hour | 1 |
| Hosted review | Hosting and review, managed review | 2 / 3 / 4 / 5 | 1 day: client agreements promise recovery within 2 hours ({{link:SOC2-SYSTEM-DESCRIPTION}}) | 2 hours | 1 hour (at most an hour of coding decisions redone) | 1 |
| Legal hold enforcement | General counsel, platform engineering | Integrity: 5 at any duration; administration 1 / 1 / 2 / 3 | Integrity: none tolerated; administration: over 1 week | Administration: 1 day | None | 1 (integrity) |
| Chain-of-custody records | Forensics, processing | Integrity: 5 if lost or altered; access 1 / 2 / 3 / 4 (needed to answer a challenge to the evidence) | Integrity: none tolerated; access: 3 days | Access: 1 day | None | 1 (integrity) |
| Incident response and breach notification | Security and GRC, general counsel | Starts within the hour in any outage; notification clocks run regardless ({{link:PLAN-IR}}) | 1 hour to start | Immediate (works without the platform) | - | 1 |
| Platform change and recovery (the pipeline) | Platform engineering | During an incident 2 / 3 / 4 / 5 (nothing else can be recovered); otherwise 1 | 4 hours during an incident: the Tier 1 processes depend on it | 1 hour | None (git and replicated state) | 1 (recovery dependency) |
| Intake of new collections | Forensics, processing | 1 / 2 / 3 / 4 | 3 days | 1 day | None: source media stay in the evidence locker until the matter closes, so intake can be repeated | 2 |
| Processing | Data processing | 1 / 2 / 3 / 4 | 3 days | 1 day | 1 day: re-run from the originals | 2 |
| Security monitoring and audit logs | Security and GRC | 2 / 3 / 4 / 4 (an attack in progress goes unseen) | 1 day | 1 day | See finding F3 | 2 |
| Support desk | Support desk | 1 / 1 / 2 / 3 (email and phone still reach the team) | Over 1 week; 1 week planned | 3 days | - | 3 |
| Forensic collection in the field | Forensics lab | 1 / 2 / 3 / 4 (a custodian's data may be lost before it is preserved) | 3 days | 2 days (a second examiner and kit) | - | 2 (outside the platform) |
| Billing, sales and people operations | Finance, sales, people operations | 1 / 1 / 1 / 2 | Over 1 week; 2 weeks planned | 1 week | 1 day | 4 |

A *broken legal hold* means held data was deleted or changed while the hold
applied. Courts call that spoliation - destroying evidence - and can
sanction the client for it, which is why it is scored 5 at any duration.

## 3. What must keep working during a disruption

The minimum level of service, whatever the cause:

1. Every legal hold stays intact, and every chain-of-custody record stays
   intact and provable.
2. A client with a deadline at risk hears from client services within
   4 hours of the disruption. If the platform cannot be back in time, the
   client's counsel asks the court for an extension (the owner's decision in
   the tabletop exercise of 2026-10-15).
3. Incident response and breach notification run without the platform: the
   contact list is kept outside the repository, and the plan is in git and
   on the published site.

## 4. Recovery order

1. Identity and the pipeline - nothing else can be recovered without them.
2. Matter storage and the database - then verify holds and hashes before
   anyone uses them.
3. The review application.
4. Productions due soonest.
5. Intake and processing.
6. Monitoring catch-up: confirm logs are flowing and review the outage window.
7. Everything else.

## 5. Critical assets

| Asset | Supports | Protection today | Recovery path |
|---|---|---|---|
| Microsoft Entra ID (ETSU's tenant) | Every sign-in, including recovery work | ETSU's multi-factor authentication; a Microsoft global service | None in the company's control (finding F4) |
| Azure DevOps project and the Managed DevOps Pools | Every change and every recovery | Pull-request-only main branch, approvals, a pool in each of two regions | The other region's pool; the break-glass runbook for an Azure DevOps outage ({{link:REF-BREAK-GLASS}}) |
| Terraform state, in three regions | Every change | Identity-only access, versioning, delete locks, copied to all three regions after every apply (ADR-0013; checked nightly until 2026-10-29) | Any region's replica |
| Production database (Azure SQL, West US; deleted in wind-down W-7, 2026-10-31 - its long-term backups kept until they expire) | Sessions, coding, productions and audit events of the review platform (append-only ledger tables) | Until W-7: geo-redundant backups, 7 days point-in-time, weekly and monthly long-term copies (Locked) | Geo-restore to Canada Central, measured at 48 minutes (2026-09-27) and 33 minutes 41 seconds (app drill, 2026-10-25); the DNS alias keeps the address ({{link:REF-DR-RUNBOOK}}) |
| Key vaults, prod and prod DR | Connection settings | Soft delete; every secret written to both vaults | The DR vault is already populated |
| Matter storage (`stiaclabmatterprodwus`) | Originals, holds, productions | Built: a container and a key per matter, read-access geo-redundant, every matter under legal hold (overwrites refused by Azure) | Read from the secondary region; GAP-CP-IMMUTABLE-BACKUP closed 2026-10-25 (PR 2c), before client data |
| Log Analytics workspaces | Investigations; proof of who saw what | 365-day retention, role-based access | Canada Central has its own workspace; West US history: finding F3 |
| Compliance evidence storage | Audit evidence | Write-once for 365 days, in two regions | The other region's copy |
| Review application (`app-iaclab-review-prod-wus`) | Review and production | Built: F1 (free) in West US since wind-down W-5 (B1 until 2026-10-31), its own identity, no secrets | A cold copy in Canada Central, created by a one-line PR; proven in the app drill of 2026-10-25 (reads from the matter account's secondary; productions paused) |

## 6. Supplier criticality

| Supplier | Real or simulated | Supports | Criticality | Fallback |
|---|---|---|---|---|
| Microsoft (Azure, Entra ID, Azure DevOps) | Real | Everything | Critical | Multi-region design; no second cloud (risk R-24) |
| ETSU (identity tenant) | Real | Every sign-in; the region policy | Critical | None: one identity provider (finding F4) |
| HashiCorp (Terraform) | Real | Changes only | Moderate | Pinned versions with checksums; running services do not depend on it |
| Staffing agencies (contract reviewers) | Simulated | Managed review | High | Two agencies under contract, either able to staff a matter |
| Secure courier | Simulated | Moving physical evidence | Moderate | Tracked, sealed transport; a custody form at every hand-off |
| Forensic tool vendors | Simulated | Imaging and collection | Moderate | Validated tools; hashes cross-checked with a second tool |

The real suppliers are reviewed in {{link:REG-SUPPLIERS}}.

## 7. Findings

| | Finding | Result |
|---|---|---|
| F1 | The approved platform targets - recovery in 2 hours, at most 1 hour of data lost (owner, 2026-09-28) - fit inside every Tier 1 tolerance; the shortest is 12 hours | Targets confirmed; drill measured 48 minutes |
| F2 | Holds, custody records, originals and completed productions cannot lose any data | Matter storage is built write-once and geo-redundant in stage 07; GAP-CP-IMMUTABLE-BACKUP closed 2026-10-25 (PR 2c), before client data is loaded |
| F3 | Production's audit-log history is held only in West US; a permanent loss of that region would lose it | Closed 2026-10-25: every production and shared log is also written to its region's geo-redundant, write-once archive under a Locked policy (GAP-AU-IMMUTABLE, PR 2c) |
| F4 | One identity provider: an outage of ETSU's tenant stops every sign-in, recovery included | Accepted: outside the company's control; a commercial deployment would add an emergency access path in its own tenant |
| F5 | Recovery depends on one operator (risk R-23) | Runbooks make every recovery step repeatable by another engineer |
| F6 | A failover of the built review platform has not been tested yet | Before client data is loaded, a drill must restore review in Canada Central within 2 hours and show productions regenerate with matching hashes ({{link:PLAN-BCDR}}) |

## 8. Related controls

{{control:RA-9}}

{{control:CP-2(8)}}

{{control:PM-11}}
