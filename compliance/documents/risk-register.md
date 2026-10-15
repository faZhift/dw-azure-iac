# Risk register and treatment plan

> **Status: populated** from `compliance/risks.psd1`, scored with {{link:RISK-METHOD}}. It changes only through pull requests, in the same PR as the change that affects a risk.

The register below is generated on every build. Each risk links to the
catalog controls that carry its measures and to the open gaps that keep its
residual score where it is; the gaps' plans and costs are in
{{link:GEN-POAM}}. Scores are likelihood x impact on the 1-5 scales of
{{link:RISK-METHOD}}; the appetite column applies the owner's low appetite
to the residual score.

{{risk-register}}

## Reading it

- **Accept** (1-6): within appetite; watched through the normal evidence.
- **Exception** (7-14): accepted only because the listed gaps record why it
  can't be fixed yet (budget or the organization) and what would be done;
  each is revisited at least yearly.
- **Treat** (15 or more): not allowed to stand - the pipeline's completeness
  check fails until it is treated further.
