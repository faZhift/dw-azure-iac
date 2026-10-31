# Secure development standard (infrastructure as code)

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Implemented
- All infrastructure is Terraform in a protected repository; changes by PR only.
- Every PR: `terraform fmt`, `terraform validate` (every root), the compliance
  completeness check, and a real plan.
- Environments separated (dev and prod; test too until wind-down W-4,
  2026-10-31, ADR-0016), promoted in order.
- Provider versions pinned with checksums; Terraform version enforced.
- New resource types cannot merge without a compliance mapping.
- Static security scanning of every root and module (Checkov, pinned
  version, phase C4): any finding fails the PR. A finding is either fixed
  or accepted with a written reason on the resource itself
  (`#checkov:skip=<ID>:<reason>`), so every accepted risk is reviewed in a
  PR and visible next to the code it excuses. First triage (owner,
  2026-10-06): 3 fixed (state accounts: no anonymous blob access and
  7-day soft delete; flow logs kept 365 days in prod), the rest accepted
  - mostly the public endpoints the off-Azure pipeline agent needs.
- prod and prod-dr must stay the same build (DR parity check, roadmap R2).

## 3. Related controls

{{control:SA-11}}

{{control:SR-3}}
