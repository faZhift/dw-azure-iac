# Access control and identity policy

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Principles (implemented)

- **Identity only:** every human and pipeline action uses Microsoft Entra ID
  (ETSU tenant, MFA enforced by ETSU). SQL accepts Entra ID only; state
  storage has shared keys disabled; Key Vault uses RBAC.
- **Access as code:** every role assignment is declared in Terraform and
  changed only by PR.
- **Least privilege for data planes:** e.g. Storage Blob Data Contributor on
  the state accounts only.
- **The pipeline is not a person** (stage 08d): it deploys as its own managed
  identities, whose roles live in tier 0 (`terraform/shared/identity`) and
  grant no right to change permissions. An Access checks stage proves those
  limits on every run.
- **Just-in-time human data access** (stage 08g): the owner's data roles are
  Privileged Identity Management (PIM) eligible - activated for at most 4
  hours, with a reason and multi-factor authentication - except a standing
  role on tier-0 state only. How to activate: docs/02-break-glass.md.

## 2. Known gaps

- Standing subscription Owner (the break-glass account) and standing SQL
  admin group membership for the owner - a documented exception (see
  {{control:AC-6}}).
- ETSU's MFA prompt is evidenced (2026-10-14, `compliance/evidence/`); MFA is asked once a day, so later tokens carry no MFA claim (GAP-IA-MFA-SESSION).

## 3. Quarterly access review

Every quarter (owner's cadence, 2026-10-07), in a pull request:

1. Run `pwsh -NoProfile -File scripts/Export-AccessReview.ps1`. It lists
   every Azure role assignment on the subscription and everything in it,
   including assignments inherited from above (management groups, the
   tenant root), privileged roles first. People appear by sign-in name
   without the domain. It also lists **Azure DevOps**: the members of each
   project group and of the organization's Project Collection
   Administrators, and for each Library variable group whether every
   pipeline may use it and which checks guard it - Microsoft's Azure DevOps
   SOC 2 report expects the customer to supervise access to its data there
   ({{link:REG-SUPPLIERS}}).
2. The owner confirms each assignment is still needed. Anything not needed
   is removed - in Terraform by PR if Terraform created it, or by asking
   whoever granted it (e.g. ETSU) if it comes from outside.
3. Record the review below; the PR that adds the row is the record.

### Review log

| Date | Outcome | Follow-ups |
|---|---|---|
| 2026-10-07 | Export prepared (20 assignments). Owner is the only Owner. Two accounts outside this project hold **User Access Administrator at the tenant root**, inherited by this subscription (tenant administrators' "elevate access"). Data-plane roles (Storage Blob Data Contributor, Key Vault Secrets Officer) are the owner's, as declared in Terraform; two management-group roles belong to a Microsoft monitoring service principal. Superseded by the 2026-10-14 review before sign-off (stage 08g changed the assignments). | Owner: confirm the assignments (GAP-AC-REVIEW). Root-level access: ETSU will not remove it - accepted as an exception by the owner, 2026-10-07 (GAP-AC-ROOT-ACCESS, compensated by the security-change alert). |
| 2026-10-14 | Fresh export: 50 active assignments, privileged first. The owner is the only Owner (break-glass; GAP-AC-STANDING-OWNER) and holds role-iaclab-tier0-state on the three state resource groups; the two tenant-root User Access Administrators are unchanged (GAP-AC-ROOT-ACCESS). Every other assignment is a service identity declared in Terraform: the two pipeline identities (role-iaclab-pipeline-deployer, role-iaclab-pipeline-locks, Resource Policy Contributor, Key Vault Secrets Officer on the 4 vaults, Storage Blob Data Contributor on state, evidence and flow logs), the Managed DevOps Pools service (gallery and VNet reader, role-iaclab-mdp-subnet-join), and Microsoft's monitoring service at the management group. PIM-eligible roles are not active assignments and are reviewed in Terraform. **Signed off by the owner, 2026-10-14: every assignment still needed, no removals.** | Next review due 2027-01-14. |

## 4. Related controls

{{control:AC-2}}

{{control:IA-2}}
