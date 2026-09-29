# Information security policy

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## 1. Purpose and commitment
☐ Management commitment to protect confidentiality, integrity and
availability, and to meet legal requirements (phase C5).

## 2. Principles (already practised)
- Everything as code, changed only by reviewed pull requests ({{link:PROC-CHANGE}}).
- Identity over secrets: no passwords for data access ({{link:POL-ACCESS}}).
- Deny by default on networks.
- Every resource logged ({{link:STD-LOGGING}}).
- Any single region may fail without stopping change or recovery ({{link:PLAN-BCDR}}).

## 3. Roles and responsibilities
☐ System owner, data owner, security official (HIPAA), all held by one person
(phase C5).

## 4. Supporting policies
{{link:POL-ACCESS}} · {{link:POL-DATA}} · {{link:POL-PRIVACY}} · {{link:POL-HR}} ·
{{link:POL-AUP}} · {{link:STD-CRYPTO}} · {{link:STD-LOGGING}} · {{link:STD-SECDEV}} ·
{{link:STD-RETENTION}}

## 5. Review
☐ Annual review and approval, recorded as a PR (phase C5).
