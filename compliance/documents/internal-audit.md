# Internal audit programme

> **Status: approved** by the system owner, 2026-10-15 (phase C5a). Each audit is recorded as a pull request; the programme is reviewed every year.

## 1. Objective and scope

Confirm, at least once a year, that the ISMS conforms to the company's own
requirements and to every framework in scope (ISO/IEC 27001, SOC 2, NIST CSF
and SP 800-53/800-171, PCI DSS, HIPAA, FERPA, CIS Azure), and that it is
effectively implemented - not just documented.

## 2. Schedule

| Audit | Scope | Due |
|---|---|---|
| 2026 (first) | Whole ISMS; deep dive on access control, change management and logging | By 2026-12-31 |
| Every year after | Whole ISMS; a rotating deep dive chosen from the risk register's highest residual risks | Within 12 months of the previous audit |
| Extra | After a significant incident or a major change to the business or platform | As needed |

## 3. Method: evidence, not statements

The auditor tests what the pipeline and Azure produce, never only what the
operator says:

1. **Sample changes:** pick pull requests at random from the period; check
   each had a dry run, the expected plan and recorded gate approvals
   ({{link:GEN-CHANGELOG}}).
2. **Re-perform checks:** run the completeness check and compare the latest
   policy results ({{link:GEN-POLICY}}) with the live Azure Policy state.
3. **Test controls:** for a sample of controls in {{link:GEN-SSP}}, follow
   each evidence reference to its source and confirm it still holds (for
   example, try a request the deny guardrails should refuse, in a dry run).
4. **Review records:** access reviews, drift runs, drills, alerts received.
5. **Risks:** confirm each exception's gap is still accurate and dated.

## 4. Independence

With one person in every role, the internal audit is a **self-assessment
against generated evidence**: the operator cannot be independent of their
own work. This is recorded as GAP-CA-INTERNAL-AUDIT, compensated by the
evidence being machine-produced and immutable, and by the annual management
review. With a second person or budget, an independent reviewer performs the
audit instead.

## 5. Findings

Each finding becomes either a pull request that fixes it or a gap in the
control catalog with its blocker, cost and remediation; the audit record
lists them with their status. Results feed the next management review
({{link:REC-MGMT-REVIEW}}).
