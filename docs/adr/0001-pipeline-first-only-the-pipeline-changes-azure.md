# ADR-0001: Pipeline first, and only the pipeline changes Azure

| | |
|---|---|
| Status | Accepted |
| Date | September 2026 (stage 00); nightly drift detection 2026-10-06 |
| Area | Delivery |
| Decided by | System owner |
| Evidence | [azure-pipelines.yml](../../azure-pipelines.yml), [change management](../../compliance/documents/procedure-change-management.md), [CI/CD setup](../01-cicd-setup.md) |

## Context

Most infrastructure-as-code projects write resources first and add a
pipeline once there is something to deploy. Any change made by hand - in
the portal or the command line - leaves no review, no record of intent and
no way to tell the code from reality. For an audit-ready platform, the
change process *is* the control.

## Decision

- The pipeline was built before any infrastructure (stage zero).
- **Every change is a pull request**: an automated dry run plans every
  affected root and runs the checks (format, validation, Checkov, the
  compliance completeness check, disaster-recovery parity); merging is
  deploying; every production and tier-0 apply waits for a recorded
  approval.
- **No human writes to Azure** through the portal or the command line, and
  nobody runs `terraform apply` locally. Tests and drills are Terraform
  switches flipped by pull request.
- **Nightly drift detection** plans every root and applies nothing; any
  difference means something changed outside the pipeline, and the run
  fails naming it.

## Consequences

- Every change has a reviewable diff, a plan, an approval and a deploy
  log; the change log and evidence site are generated from that history.
- Emergencies have a documented path (the break-glass runbook) rather than
  an undocumented shortcut.
- Slower for one-off fixes - a deliberate trade: speed is never bought with
  an unrecorded change.

## Alternatives considered

- **Portal or CLI changes, documented afterwards:** no proof the
  documentation matches what was done; rejected.
- **Terraform applied from a workstation:** no review trail, state
  contention, and the operator's machine becomes part of production;
  rejected.
