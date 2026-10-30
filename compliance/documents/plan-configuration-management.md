# Configuration management plan

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Baseline

The approved baseline is the Terraform code on `main`. Each root
(`terraform/shared/*`, `terraform/environments/*`) has its own state file; the
modules in `terraform/modules/` define every resource type once, so dev, test,
prod and the disaster-recovery copy are structurally identical.

## 2. Security settings enforced in code

| Setting | Where |
|---|---|
| TLS 1.2 minimum (SQL, storage), HTTPS-only storage | `terraform/modules/database`, `terraform/modules/monitoring`, `terraform/shared/state` |
| Entra ID-only SQL authentication | `terraform/modules/database` |
| Key Vault RBAC authorization | `terraform/modules/secrets` |
| No anonymous blob access; identity-only state storage | `terraform/modules/monitoring`, `terraform/shared/state` |
| Deny-by-default NSGs | `terraform/modules/networking` |
| A diagnostic setting on every resource | every module |

## 3. Versions

- Terraform providers: exact versions and checksums in each root's
  `.terraform.lock.hcl`.
- Terraform itself: the pipeline fails if the agent's version differs from
  `terraformVersion` ({{link:REF-CICD}}).

## 4. Changes and drift

Changes follow {{link:PROC-CHANGE}}.

**Nightly drift detection** (phase C4; ran from 2026-10-06 to 2026-10-29, then ended for the wind-down, ADR-0016 and GAP-CA-NIGHTLY - every merge still re-plans the roots it touches): every night at 07:00 UTC the
pipeline plans every Terraform root and applies nothing. The main branch
is always what is deployed, so any planned change is drift: something was
changed or deleted outside Terraform. The run then fails, its Drift Report
names each drifted root, and each plan lists the resources (changed
outside Terraform, and what the plan would do about it). The response is
in {{link:REF-CICD}}: either bring the code in line by pull request, or
let the next deploy put Azure back.

## 5. Related controls

{{control:CM-2}}

{{control:CM-6}}
