# Data classification and handling policy

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## 1. Classes (proposed)
| Class | Examples | Handling |
|---|---|---|
| Restricted - regulated | Education records (FERPA), PHI (HIPAA), cardholder data (PCI) | Encrypted, logged access, prod only, never in dev/test |
| Confidential | Architecture, logs, this audit set | Private storage, RBAC |
| Internal | Code | Private repository |
| Public | none | - |

☐ Phase C4: classification tags on every resource, enforced by Azure Policy.
☐ Phase C5: owner approval of the classes and handling rules.
