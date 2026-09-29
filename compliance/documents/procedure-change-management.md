# Change management procedure

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Rule

Every change to the environment is made **in Terraform, through a pull
request, applied by the pipeline**. No changes in the Azure portal or with the
command-line interface (CLI). Break-glass exceptions are listed in
{{link:REF-BREAK-GLASS}} and require the system owner's explicit decision.

## 2. Steps

1. **Branch and change** the code (and, in the same PR, the compliance
   catalog and documents the change affects).
2. **Open a pull request** to `main`. The branch is protected: nothing merges
   without a PR.
3. **Automatic dry run** (build validation): formatting and validation of
   every Terraform root, the compliance completeness check, and a real
   `terraform plan` of every root the change touches. It must pass.
4. **Review** the plan output against the intended change.
5. **Merge.** The merge run re-plans each affected root and applies only
   roots with changes, promoting dev → test → prod.
6. **Approve** each production-environment apply in Azure DevOps after
   reading its plan.
7. **Verify:** post-apply checks run automatically (login, DNS); results stay
   in the pipeline log.

## 3. Records

- Every change: the PR (description, diff, dry run), the pipeline run, the
  approval record. Summarized in {{link:GEN-CHANGELOG}}.
- Emergency changes follow the same path; only the waiting time shrinks.

## 4. Separation of duties

One person holds every role (accepted risk, see {{link:REG-RISK-ACCEPT}}).

## 5. Related controls

{{control:CM-3}}

{{control:CM-5}}

{{control:SA-10}}
