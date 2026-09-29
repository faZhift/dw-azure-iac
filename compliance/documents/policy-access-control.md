# Access control and identity policy

> **Status: partly populated.** Facts about the deployed system are filled in; sections marked ☐ are completed in the phase shown.

## 1. Principles (implemented)

- **Identity only:** every human and pipeline action uses Microsoft Entra ID
  (ETSU tenant, MFA enforced by ETSU). SQL accepts Entra ID only; state
  storage has shared keys disabled; Key Vault uses RBAC.
- **Access as code:** every role assignment is declared in Terraform and
  changed only by PR.
- **Least privilege for data planes:** e.g. Storage Blob Data Contributor on
  the state accounts only.

## 2. Known gaps

- Standing Owner rights; the pipeline runs as the owner (see {{control:AC-6}}).
- ☐ Quarterly access review recorded as a PR (phase C5).
- ☐ Evidence of ETSU's MFA requirement (owner action).

## 3. Related controls

{{control:AC-2}}

{{control:IA-2}}
