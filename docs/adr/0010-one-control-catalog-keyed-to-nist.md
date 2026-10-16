# ADR-0010: One control catalog, keyed to NIST SP 800-53

| | |
|---|---|
| Status | Accepted |
| Date | 2026-09-28 (phase C1) |
| Area | Compliance |
| Decided by | System owner |
| Evidence | [compliance README](../../compliance/README.md), [controls README](../../compliance/controls/README.md), `compliance/tools/Test-Compliance.ps1` |

## Context

Thirteen frameworks overlap heavily. Writing each control once per
framework multiplies the work and guarantees the copies drift apart.

## Decision

- **One catalog** of controls, written once and keyed by **NIST SP 800-53
  Rev. 5**, the hub to which the publishers' own crosswalks map (NIST's
  OLIR mappings, AICPA for SOC 2, CIS, Microsoft for its benchmark).
- Each framework's status is **computed** from those official crosswalks by
  strict rules - no hand-assigned statuses.
- Every audit document is either written once (policies, plans) or
  **generated on every merge** (Statement of Applicability, system security
  plan, framework matrices, plan of action, inventory).
- A **completeness check** fails any pull request that leaves a control
  without evidence, a resource type unmapped, or a reference broken.
- Licensed standards are referenced by control ID in our own words.

## Consequences

- One change to a control updates every framework it supports.
- The evidence site is rebuilt and stored write-once in two regions after
  every deploy; an auditor receives one time-limited link.

## Alternatives considered

- **One spreadsheet per framework:** manual, inconsistent and unverifiable;
  rejected.
- **A commercial governance, risk and compliance tool:** beyond the budget,
  and it would hold the evidence outside the code that produces it.
