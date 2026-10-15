# ADR-0011: A risk register as code, with an enforced appetite

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-15 (phase C5a) |
| Area | Risk |
| Decided by | System owner |
| Evidence | [risk methodology](../../compliance/documents/risk-methodology.md), [risk register](../../compliance/documents/risk-register.md), `compliance/risks.psd1` |

## Context

A risk register in a document records judgement, but nothing stops a
change from leaving a risk outside appetite, or a risk citing a control
that no longer exists.

## Decision

- The register is a data file next to the code: each risk has a source
  (external, insider, error, supplier, environmental), inherent and
  residual scores on a 5 x 5 scale, a treatment, the controls that carry
  its measures and the gaps that keep it open.
- **Low appetite, enforced on every pull request:** a residual score of 15
  or more fails the pipeline; 7 to 14 is allowed only as a recorded
  exception with a gap; a risk citing a closed gap or a missing control
  fails.

## Consequences

- The register cannot silently fall out of step with the controls.
- Every exception is visible with its gap, cost and plan.

## Alternatives considered

- **A risk register in a document only:** no enforcement; rejected.
