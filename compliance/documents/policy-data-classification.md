# Data classification and handling policy

> **Status: approved** by the system owner (classes 2026-10-08; matter labels 2026-10-15, phase C5c). Changed only through pull requests.

## 1. Classes
| Class | Examples | Handling |
|---|---|---|
| Restricted - regulated | Education records (FERPA), PHI (HIPAA), cardholder data (PCI) | Encrypted, logged access, prod only, never in dev/test |
| Confidential | Architecture, logs, this audit set | Private storage, RBAC |
| Internal | Code | Private repository |
| Public | none | - |

Phase C4 (owner, 2026-10-08): every taggable resource carries
`data_classification` = `restricted`, `confidential`, `internal` or
`public`, set in Terraform; a custom audit-only Azure Policy
(`pa-iaclab-audit-data-classification`) reports any resource missing it
(results in {{link:GEN-POLICY}}).

| Class | Applied to |
|---|---|
| restricted | prod and prod DR SQL servers and databases, Key Vaults |
| confidential | log workspaces; flow-log, state and evidence storage |
| internal | resource groups, networks, NSGs, alerting; all of dev and test |
| public | nothing today |

## 2. Matter labels (client data, stage 07)

Client data is always **Restricted**. Within it, each matter - and each
document, where it differs - carries labels that tighten handling:

| Label | Set when | Extra handling |
|---|---|---|
| `phi` | Health information found or declared | HIPAA business associate terms ({{link:REG-BAA}}); HIPAA analysis ({{link:HIPAA-RISK-ANALYSIS}}) |
| `education-record` | A school's student records | {{link:FERPA-HANDLING}}; disclosure log to the school |
| `cardholder` | Card numbers detected | PCI DSS controls; PANs masked in review and redacted in productions ({{link:PCI-SCOPE}}) |
| `pii` | Personal data under state laws | Processor terms ({{link:POL-PRIVACY}}) |
| `aeo` | Protective order: Attorneys' Eyes Only | Only reviewers the order allows; never exported except as ordered |
| `privileged` | Designated privileged in review | Blocked from productions; logged if overridden |
| `legal-hold` | A hold applies | Write-once until released by PR ({{link:STD-RETENTION}}) |

The highest-risk label decides the handling when several apply.
