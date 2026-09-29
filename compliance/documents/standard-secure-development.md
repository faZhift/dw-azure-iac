# Secure development standard (infrastructure as code)

> **Status: partly populated.** Facts about the deployed system are filled in; sections marked ☐ are completed in the phase shown.

## 1. Implemented
- All infrastructure is Terraform in a protected repository; changes by PR only.
- Every PR: `terraform fmt`, `terraform validate` (every root), the compliance
  completeness check, and a real plan.
- Environments separated (dev, test, prod), promoted in order.
- Provider versions pinned with checksums; Terraform version enforced.
- New resource types cannot merge without a compliance mapping.

## 2. Planned
- ☐ Static security scanning (Checkov) in the pipeline (phase C4).

## 3. Related controls

{{control:SA-11}}

{{control:SR-3}}
