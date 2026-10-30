# Accepted risks and exceptions

> **Status: populated.** Re-approved every year in the management review; changed only through pull requests, in the same PR as the acceptance it records.

The environment is held to the standard of a certified system. Where a
control is not fully met, the reason is recorded here, what **would** be done
without the constraint, and what compensates today. Budget-blocked items are
considered and priced, not ignored.

## 1. Separation of duties (accepted)

One person writes, approves and applies every change. **Compensating
controls:** mandatory PRs with automated dry runs; recorded approvals for
every production apply; immutable git and pipeline history; drift detection on every merge (nightly until 2026-10-29)
detection, which flags any change made outside the pipeline (phase C4). **Would do:** a second person as required reviewer and
production approver. The company's designed separation of duties is in
{{link:ORG-ROLES}}.

## 2. Tenant administrators' root access (exception)

Two ETSU tenant administrators hold User Access Administrator at the
tenant root, inherited by this subscription (found by the first access
review, 2026-10-07). ETSU will not remove it; the owner accepted it as an
exception the same day. **Compensating controls:** the security-change
alert emails the owner on every role-assignment change here, and the
quarterly access review re-checks the root assignments. **Would do:**
remove standing elevated access (Microsoft's guidance).

## 3. Accepted Azure Policy findings (exemptions)

The report-only policy initiatives check far more than this environment
can or should meet. Findings that are **blocked** - by budget, by ETSU's
tenant, or because the check looks for a retired way of doing something we
do another way - are recorded as Azure Policy exemptions in
`terraform/shared/subscription/exemptions.tf`, each with a category
(*Waiver*: risk accepted; *Mitigated*: intent met another way), the reason,
and the best-practice fix it would otherwise get. Every exemption expires
after one year and is renewed only by a reviewed PR. Design trade-offs are
**not** waived: the owner's rule (2026-10-08) is to fix them the
best-practice way wherever feasible. The live list, with reasons, is in
GEN-POLICY under "Accepted findings".

## 4. Gaps blocked by budget or organization

{{accepted-risks}}

## 5. Approval

Each acceptance was approved by the owner when it was made (dates above and
in each gap); together they are re-approved every year in the management
review ({{link:REC-MGMT-REVIEW}} - first: 2026-10-15). Every acceptance that
leaves a risk in the exception band is linked from the
{{link:RISK-REGISTER}}, where the pipeline checks it stays within the
appetite.
