# ADR-0009: Report everything, deny what already passes

| | |
|---|---|
| Status | Accepted |
| Date | 2026-09-29 (report-only benchmarks); 2026-10-09 and 2026-10-14 (deny guardrails) |
| Area | Governance |
| Decided by | System owner |
| Evidence | `terraform/shared/subscription/main.tf`, `guardrails.tf`, `exemptions.tf`, the evidence site's Azure Policy results |

## Context

Azure Policy's benchmark initiatives (ISO 27001, CIS, NIST, PCI DSS,
HIPAA, SOC 2 and more) check far more than any one environment meets.
Assigning them to deny would block legitimate work; assigning them only to
report lets a fixed problem quietly come back.

## Decision

- **Report:** every benchmark initiative is assigned report-only, and its
  results are published to the evidence site after every deploy.
- **Deny what already passes:** once a check passes everywhere, it becomes a
  **deny guardrail** - nine groups (G1 to G9), sixteen rules today:
  secure transfer, TLS 1.2, no public blobs, no storage keys (and none
  expired), no classic storage, storage and Key Vault firewalls, Entra-only
  SQL and log ingestion, soft delete, and resources in their resource
  group's region. Since G9 (2026-10-17), every report-only policy that
  offers Deny and is evaluated here denies; the rest are "audit if not
  exists" or audit-only checks, enforced by Terraform review, Checkov and
  nightly drift detection instead.
- **Exempt explicitly:** a finding that cannot be met is an exemption with a
  category (waiver or mitigated), the reason, the fix it would otherwise
  get, and a one-year expiry.
- An **hourly alert** emails the owner if any assignment regresses.

## Consequences

- Every assignment is 100% compliant or exempt, with every exemption
  explained.
- A guardrail refuses a bad change only when it is applied: a Terraform
  plan cannot see Azure Policy's verdict. That is why a check becomes a
  guardrail only once the code already passes it everywhere.

## Alternatives considered

- **Deny everything a benchmark asks for:** blocks legitimate designs;
  rejected.
- **Report only:** regressions possible; rejected.
