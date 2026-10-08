# Data classification and handling policy

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## 1. Classes (proposed)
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
☐ Phase C5: owner approval of the classes and handling rules.
