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

## 2. Gaps blocked by budget or organization

{{accepted-risks}}

## 3. Approval

☐ Owner approval of each acceptance, annually (phase C5).
