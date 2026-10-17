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
