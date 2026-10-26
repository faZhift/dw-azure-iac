# HIPAA security risk analysis

> **Status: approved** by the system owner, 2026-10-15 (phase C5c), per 45 CFR 164.308(a)(1)(ii)(A). Repeated every year, before any electronic protected health information (ePHI) is loaded, and with any change to where ePHI is held.

## 1. Scope

DW Security Services, LLC handles ePHI as a **business associate** when a
covered entity's records are collected for a matter (for example, a
hospital's malpractice defense). **No ePHI is held today**: client data is
loaded only after stage 07 builds the platform and its controls. This
analysis covers where ePHI **will** be, so those controls are designed in.

| Where ePHI would be | Platform part |
|---|---|
| Collected originals | A container per matter in `stiaclabmatterprodwus`, its own key, under legal hold (built; synthetic data only) |
| Processed text, metadata, review database | The prod review database (built); processing storage (designed, not in the first version) |
| Productions | Under `productions/` in the matter's container, delivered by expiring link with an access code (built) |
| Backups and recovery copies | Database backups (geo-redundant), recovery region Canada Central |
| Logs | Log Analytics - designed to hold who and what, not document content |

## 2. Threats, vulnerabilities and risk levels

The analysis uses the company's risk method ({{link:RISK-METHOD}}: 5x5,
low appetite) and its register ({{link:RISK-REGISTER}}). The risks that
apply to ePHI, with today's residual levels:

| Risk | Threat to ePHI | Residual | Treatment |
|---|---|---|---|
| R-01 | One client's records exposed to another matter | 1 x 5 = 5 | Avoid until stage 07 per-matter isolation and intake verification |
| R-25 | Outside attacker breaks into the review platform | 1 x 5 = 5 | Avoid until stage 07 MFA, authorization and testing |
| R-05 | Reviewer misuse | 1 x 4 = 4 | Avoid until conflicts checks, downloads off, training |
| R-04 | Unredacted health data in a production | 1 x 4 = 4 | Avoid until designations and redaction exist |
| R-26 | Ransomware destroys data and backups | 1 x 4 = 4 | Modify: locked write-once long-term backups, state copies and evidence (2026-10-25) |
| R-09 | Owner account takeover | 2 x 5 = 10 | Exception: GAP-IA-MFA-SESSION, GAP-AC-STANDING-OWNER |
| R-17 | An attack on data services goes unnoticed | 3 x 3 = 9 | Exception: GAP-SI-THREAT-DETECTION, GAP-RA-SQL-VA |
| R-16 | Audit logs altered or purged | 1 x 4 = 4 | Retain: locked write-once log archives in every region (2026-10-25) |
| R-07 | Recovery copies outside the US | 3 x 3 = 9 | Exception: GAP-CM-RESIDENCY |
| R-06 | A breach handled without a plan | 1 x 5 = 5 | Plan approved and exercised (2026-10-15) |

## 3. Current safeguards

Mapped requirement by requirement in {{link:GEN-HIPAA-MATRIX}}. In short:
**administrative** - risk management, sanctions ({{link:POL-AUP}}),
information system activity review (alerts, access reviews), security
official (owner), training (role-specific HIPAA training required by
{{link:POL-HR}}; not taken in the lab, which holds no health records), incident procedures
({{link:PLAN-IR}}), contingency plan ({{link:PLAN-BCDR}}, drilled);
**physical** - inherited from Microsoft ({{link:STMT-PHYSICAL}});
**technical** - unique identities with MFA and just-in-time data roles,
audit logs for 365 days, integrity through write-once evidence and hashing,
TLS 1.2 in transit, encryption at rest everywhere.

## 4. Risk management plan

Before the first ePHI is loaded:

1. Stage 07 delivers the controls that the "Avoid" risks above require, and
   this analysis is repeated against the built platform.
2. Every business associate agreement is signed and recorded
   ({{link:REG-BAA}}), including confirmation that Microsoft's agreement
   covers the subscription in use.
3. Everyone assigned to the matter holds a current HIPAA training
   certificate ({{link:POL-HR}}) and reviewers are screened
   (GAP-PS-SCREENING).

The exceptions stay within appetite and are revisited at least yearly
through their gaps.
