# Manual change register (changes the pipeline can't make)

> **Status: populated.** It changes only through pull requests. Started 2026-10-17 ({{link:PROC-CHANGE}} section 6).

The pipeline makes every change to Azure. A few settings sit outside what
its identity may change, so the owner makes them by hand in the product's
own console:

- **Azure DevOps:** branch policies, environment approvals and checks,
  Library variable groups, their permissions and checks;
- **the ETSU tenant**, through ETSU's own processes;
- **the owner's workstation.**

Each one is entered here the same day. So is any break-glass action
({{link:REF-BREAK-GLASS}}). An entry records:

- what changed, and why;
- who made it;
- how the result was verified.

Managing the Azure DevOps settings as code is recorded as
GAP-CM-ADO-AS-CODE.

**Before this register:** the one-time setup made between 2026-09-21 and
2026-10-16 is described step by step in {{link:REF-CICD}}. This includes
the project, the agent pools, the environments and their approvals, the
variable groups and the build validation policy on `main`. The quarterly
access review ({{link:POL-ACCESS}}) has listed the current settings since
2026-10-16.

## Changes

| Date | System | Change | Why | Made by | Verified |
|---|---|---|---|---|---|
| 2026-10-16 | Azure DevOps | Library variable group `vg-iaclab-prod-secrets`: a **Branch control** check (created 02:20 UTC). It has three settings: allowed branches `refs/heads/main`; the branch must be protected; branches of unknown protection status are refused. | Pull request dry runs must never receive production secret values. Only runs from the protected `main` branch may use the group (GAP-SC-PR-SECRETS, closed 2026-10-16) | Owner, Azure DevOps web console | Read back on 2026-10-17 from the Azure DevOps checks API. The quarterly access-review export now prints the check and its settings (`scripts/Export-AccessReview.ps1`) |
| 2026-10-17 | Owner's workstation (Windows 11 Pro) | Screen lock. Display off and sleep after 15 minutes, with a password required on wake. Then Local Security Policy "Interactive logon: Machine inactivity limit" set to **300 seconds** | AC-11 and POL-AUP section 3 (lock after 5 minutes or less). Azure's SOC 2 report lists a workstation inactivity lock among the controls it expects of customers (REG-SUPPLIERS, GAP-SA-SUPPLIER-REVIEW) | Owner, Windows Settings and Local Security Policy | Read back on 2026-10-17. Power settings: display off and sleep after 900 seconds when plugged in, "Require a password on wakeup" on both plugged in and on battery. Registry: `InactivityTimeoutSecs` = 300, with no Group Policy override |

| 2026-10-31 | Azure DevOps | **Removed**, for the teardown: the **Approval** check on environment `production` (check 1: the owner as approver, 12-hour timeout), and the **Build validation** policy on `main` (policy 1, "PR validation: Validate + Plan Dev", blocking). Their exact settings were exported first (`ado-gates-backup-2026-10-31.json`, kept by the owner) so they can be put back as they were | The site is frozen (W-2, W-3), and the owner chose to tear the rest down without approving each step (ADR-0016, wind-down). The pipeline's own site guard, added the same day, refuses any plan that would delete the public site | Assistant, on the owner's instruction in the session of 2026-10-31, through the Azure DevOps REST API | Read back at once: 0 checks on `production`, 0 policies in the project. The running deploy #20261031.6's waiting gate cleared by itself |
| 2026-10-31 | Azure DevOps | Library variable group `vg-iaclab-prod-secrets`, Branch control check 41: **"the branch must be protected" turned off** (allowed branches stay `refs/heads/main`; unknown status still refused). Settings exported first (`ado-check-41-backup-2026-10-31.json`) | With the build-validation policy gone, `main` no longer counts as protected, so the check refused Apply Prod of #20261031.6 ("Branch protection check failed") and would refuse every stage that links prod's secrets during the teardown | Assistant, on the owner's teardown instruction of 2026-10-31, through the Azure DevOps REST API | Read back at once: `ensureProtectionOfBranch` false |

## Quarterly reconciliation

With each quarterly access review, the owner compares this register with
two sources:
- the access-review export;
- the Azure DevOps audit log (Organization settings → Auditing).

A change found in either source and missing here is entered, with how it
was missed.

| Date | Period | Result |
|---|---|---|
| | 2026-10-17 to the next access review (due 2027-01-14) | First reconciliation due with that review |
