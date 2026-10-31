# Change management procedure

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes. Rewritten 2026-10-17 (owner's decision): change classes, emergency changes, post-implementation reviews, changes the pipeline cannot make, and change windows.

## 1. Rule

Every change to the environment is made **in Terraform, through a pull
request, applied by the pipeline**. No changes in the Azure portal or with the
command-line interface (CLI). Break-glass exceptions are listed in
{{link:REF-BREAK-GLASS}} and require the system owner's explicit decision.
The few changes the pipeline cannot make (section 6) are recorded in
{{link:REG-CHANGES-MANUAL}}.

## 2. How the usual change-management terms map here

| Term | Here |
|---|---|
| Change request (ticket) | The **pull request**: its description (from the pull request template), diff, dry run and discussion |
| Impact analysis | The template's risk, impact and rollback sections, and the dry run's `terraform plan` of every affected root |
| Testing | The dry run (format, validation, compliance completeness check, Checkov scan, real plans) and promotion dev → test → prod |
| Change advisory board (CAB) approval | **Merging** the pull request, and the recorded **approval at each production gate** after reading that gate's plan |
| Implementation | The merge run: it re-plans every affected root and applies only roots with changes |
| Post-implementation verification | The pipeline's post-apply checks, drift detection that night, and the evidence snapshot |
| Change record | The pull request, the pipeline run and its approvals, summarized in {{link:GEN-CHANGELOG}} |
| Post-implementation review | {{link:REG-CHANGES-PIR}}, for every failed or emergency change |

## 3. Change classes

| Class | What qualifies | Path |
|---|---|---|
| **Standard** (pre-approved) | Documents, compliance records and comments only; or code whose every plan shows **no changes** in Azure | Pull request and dry run; merging is the approval. No production gate opens when nothing changes |
| **Normal** | Anything that changes Azure | The full path (section 4); every production gate approved after reading its plan |
| **Emergency** | Only: an incident under {{link:PLAN-IR}} at severity SEV1 or SEV2; a region outage or failover ({{link:PLAN-BCDR}}); a guardrail or lock that blocks a fix to an active security problem | Section 5 |

When in doubt, a change is Normal. The class is stated in the pull
request's description.

## 4. Steps of a normal change

1. **Branch and change** the code (and, in the same pull request, the
   compliance catalog and documents the change affects).
2. **Open a pull request** to `main`. The description follows the
   template (`.azuredevops/pull_request_template.md`): why, class, the
   expected plan of each affected root, risk and impact, rollback plan,
   test evidence, controls and documents touched, and the owner's sign-off
   on any new name or diagnostic setting. The branch is protected: nothing
   merges without a pull request.
3. **Automatic dry run** (build validation): formatting and validation of
   every Terraform root, the compliance completeness check, a Checkov
   scan, and a real `terraform plan` of every root the change touches. It
   must pass. Nothing is pushed to the branch while it runs.
4. **Review** each plan against the expected plan in the description.
   Any difference stops the change until it is explained.
5. **Merge.** The merge run re-plans each affected root and applies only
   roots with changes, promoting dev → test → prod.
6. **Approve** each production gate in Azure DevOps after reading its
   plan. Changes that remove a delete lock also wait for the owner's
   manual verification. **Suspended for the teardown (owner,
   2026-10-31; ADR-0016):** no gate, no build-validation policy and no
   lock verification; every plan's site guard fails the run if it would
   delete or replace the public site, its identity, the Terraform state or
   the evidence it is built from (`scripts/generate-pipeline.py`,
   PROTECTED_NAMES). The settings removed are in {{link:REG-CHANGES-MANUAL}}.
7. **Verify:** post-apply checks run automatically (sign-ins, DNS, the
   pipeline identity's own limits), the evidence snapshot is published,
   and the next plan of each root confirms Azure matches `main` (the
   nightly drift run did so until 2026-10-29).

**If a change fails** (a stage fails, or the change must be reversed), it
is fixed forward by another pull request - never by hand - and recorded in
{{link:REG-CHANGES-PIR}} within five working days: what failed, the impact,
the root cause, the fix, and what was changed so it does not recur.

## 5. Emergency changes

- **Still through the pipeline**, by pull request: the path is the same and
  only the waiting shrinks. The description says "Emergency" and names the
  trigger (an incident number, the outage).
- **Shortened review** is allowed; skipping the dry run, the production
  gates or the plan reading is not.
- **Break-glass** actions outside the pipeline are allowed only where
  {{link:REF-BREAK-GLASS}} describes them, on the owner's explicit
  decision, and each is entered in {{link:REG-CHANGES-MANUAL}} the same day.
- **Every emergency change gets a post-implementation review** in
  {{link:REG-CHANGES-PIR}} within five working days, whether or not it
  succeeded, and any temporary measure (an Audit-mode guardrail, a lifted
  lock, an emergency firewall `Allow`) is reversed by pull request.

## 6. Changes the pipeline cannot make

Some settings live outside what the pipeline's identity may change:
Azure DevOps itself (branch policies, environment approvals and checks,
Library permissions and checks), the ETSU tenant, and the owner's
workstation. These are made by the owner in each product's own console, and
each one is recorded in {{link:REG-CHANGES-MANUAL}} the same day: date,
what changed, why, and how it was verified. **Quarterly**, with the access
review ({{link:POL-ACCESS}}), the register is reconciled against the
Azure DevOps audit log and the access-review export: any change found
there and missing here is entered and explained. Managing these settings as
code is recorded as GAP-CM-ADO-AS-CODE.

## 7. Change windows

Company policy (DW Security Services, LLC):

- **Freeze:** no Normal changes to production in the 48 hours before a
  client production or a court deadline the platform serves, nor while a
  disaster-recovery failover is active. Standard and Emergency changes are
  allowed.
- **Preferred window:** Normal production changes start when the owner can
  watch them through to the evidence snapshot (about an hour), never just
  before leaving them unattended.
- **Today:** there are no real clients or deadlines
  ({{link:STMT-REAL-SIMULATED}}), so the freeze is policy only. When stage
  07 serves clients, the production environment's Azure DevOps checks
  would enforce it (a business-hours check, or a manual freeze switch).

## 8. Separation of duties

One person holds every role: author, reviewer, approver and implementer
(accepted risk, {{link:REG-RISK-ACCEPT}}; risk R-10). **Compensating
controls**, each automatic and recorded:

- Nothing reaches `main` without a pull request and a passing dry run.
- Checkov fails any insecure setting not fixed or accepted with a written
  reason on the resource itself.
- Azure Policy deny guardrails (G1-G10) refuse insecure settings whoever
  applies them, the owner included.
- Every production apply waits for a recorded approval.
- The pipeline identity cannot change its own permissions, agents or tier-0
  state, proven on every run by the access checks.
- Drift detection (every merge's plan; every root nightly until 2026-10-29) fails, naming the resource, on any change made
  outside the pipeline.
- Git history, pipeline runs, approvals and write-once evidence and state
  copies cannot be quietly rewritten.
- Most changes are drafted by an AI assistant and reviewed by the owner
  before merging: a second reader of every change, though not a second
  person.

**Would do:** a second person as required reviewer and production approver.

## 9. Measures

Reviewed each year in {{link:REC-MGMT-REVIEW}}: the number of changes
merged, the **change failure rate** (failed deploy runs on `main` divided by
all deploy runs on `main`; from {{link:REG-CHANGES-PIR}}), emergency changes,
and manual changes recorded.

## 10. Related controls

{{control:CM-3}}

{{control:CM-4}}

{{control:CM-5}}

{{control:SA-10}}
