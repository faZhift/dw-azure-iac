# Accepted risks and exceptions

> **Status: partly populated.** Facts about the deployed system are filled in; sections marked ☐ are completed in the phase shown.

The environment is held to the standard of a certified system. Where a
control is not fully met, the reason is recorded here, what **would** be done
without the constraint, and what compensates today. Budget-blocked items are
considered and priced, not ignored.

## 1. Separation of duties (accepted)

One person writes, approves and applies every change. **Compensating
controls:** mandatory PRs with automated dry runs; recorded approvals for
every production apply; immutable git and pipeline history; nightly drift
detection, which flags any change made outside the pipeline (phase C4). **Would do:** a second person as required reviewer and
production approver.

## 2. Tenant administrators' root access (exception)

Two ETSU tenant administrators hold User Access Administrator at the
tenant root, inherited by this subscription (found by the first access
review, 2026-10-07). ETSU will not remove it; the owner accepted it as an
exception the same day. **Compensating controls:** the security-change
alert emails the owner on every role-assignment change here, and the
quarterly access review re-checks the root assignments. **Would do:**
remove standing elevated access (Microsoft's guidance).

## 3. Gaps blocked by budget or organization

{{accepted-risks}}

## 4. Approval

☐ Owner approval of each acceptance, annually (phase C5).
