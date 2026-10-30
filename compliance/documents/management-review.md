# Management review records

> **Status: populated.** One record per review (at least yearly, ISO/IEC 27001 clause 9.3), added by pull request; the merged PR is the record of approval.

## Review 2026-10-15 (first review)

**Attendees:** the system owner (all roles; see {{link:POL-ISP}}).

### Inputs

| Input (clause 9.3.2) | Status |
|---|---|
| Actions from previous reviews | None - first review |
| Changes in context | The environment now serves a defined business: DW Security Services, LLC, an eDiscovery provider ({{link:ISMS-SCOPE}}). Client data varies by matter, which brings HIPAA (as a business associate), FERPA, PCI DSS for cardholder matters, state privacy laws and court orders into scope |
| Performance and monitoring | Every Azure Policy assignment - ten frameworks, the Microsoft cloud security benchmark, the tagging audit and the deny guardrails - at 100% compliant or exempt (2026-10-15); hourly alert on any regression; nightly drift runs "No changes" (until 2026-10-29, when the schedule ended for the wind-down); failed runs email the owner |
| Audit results | No internal audit yet; programme approved today ({{link:PROG-AUDIT}}), first audit due by 2026-12-31 |
| Risk status | Risk register assessed today ({{link:RISK-REGISTER}}): 24 risks, none outside appetite; exceptions recorded with their gaps |
| Nonconformities and corrective actions | GAP-IA-MFA-REMEMBER was found to be wrongly worded (the owner never uses "remember this device") and corrected as GAP-IA-MFA-SESSION (2026-10-15) |
| Interested parties' feedback | None yet (no clients) |
| Opportunities for improvement | Stage 07 builds the review platform; C5b incident response with a tabletop exercise; C5c privacy, retention and supplier documents |

### Decisions (clause 9.3.3)

1. **Risk method approved:** 5x5 likelihood x impact; **low appetite** - residual 1-6 accepted, 7-14 only as a recorded exception, 15 or more must be treated ({{link:RISK-METHOD}}).
2. **Business defined** as DW Security Services, LLC (eDiscovery); profile, client-data regimes and objectives approved ({{link:ISMS-SCOPE}}).
3. **No client data is loaded** until the platform and its controls exist (stage 07) and the incident response plan is written and exercised (C5b).
4. **Data residency:** the lab is limited to its allowed regions, so Canada Central stays the recovery region; a production deployment for US-only clients would use US-only primary and recovery regions (GAP-CM-RESIDENCY).
5. **Card numbers in client data** are detected and redacted in processing; such matters are handled to PCI DSS controls; the company takes no card payments.
6. **Information security policy approved** ({{link:POL-ISP}}).
7. **Next actions:** C5b, then C5c; stage 07 design; first internal audit by 2026-12-31; next management review by 2027-10-15.
