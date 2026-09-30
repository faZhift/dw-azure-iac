# compliance/ - audit evidence as code

The environment is built to be audit-ready for every framework in
[`frameworks.psd1`](frameworks.psd1): ISO/IEC 27001:2022 (with 27017,
27018, 27701), CIS Microsoft Azure Foundations, NIST CSF 2.0, NIST SP 800-53
Rev. 5 and 800-171 Rev. 3, SOC 2, PCI DSS v4.0.1, HIPAA, FERPA and the
Microsoft Cloud Security Benchmark. The goal is **alignment with evidence**:
an auditor for any of them gets a complete, current document set. (The
environment is designed as if it holds education, health and card data; no
real regulated data is loaded.)

## How it fits together

```
controls/*.psd1      one catalog of controls, keyed by NIST SP 800-53 Rev. 5
catalogs/*.json      each framework's FULL control list + NIST's official
                     crosswalk to 800-53 (generated; see catalogs/README.md)
frameworks.psd1      the frameworks, and which documents each auditor receives
documents.psd1       every document: authored, generated, or an existing runbook
documents/*.md       the authored documents (policies, plans, statements)
resource-map.psd1    every Terraform resource type -> the controls it serves
tools/               Test-Compliance.ps1 (the check), Build-ComplianceSite.ps1,
                     import_framework_catalogs.py (refreshes catalogs/)
```

**Implement once, map many.** A control is written once, with how this
environment meets it, its evidence and its gaps. Which ISO, CSF and
800-171 controls it satisfies comes from NIST's published crosswalks, not
from judgement, and every framework control is listed, so what's *not*
covered yet is as visible as what is. The ISO Statement of
Applicability, the NIST system security plan, the CSF profile and the SOC 2 /
PCI / HIPAA matrices are all **generated** from the same catalog, so they
can't disagree with each other or with the code.

## Updated by pull requests, never by hand

- A PR that changes infrastructure also updates the controls and documents it
  affects. The pipeline's **Compliance** job fails the PR if the catalog is
  inconsistent. That includes a new Terraform resource type that isn't mapped
  to controls in `resource-map.psd1`, so nothing is deployed without a
  compliance decision.
- Every run rebuilds the evidence site from that exact commit and publishes it
  as the pipeline artifact `compliance-site`. Generated documents (inventory,
  change log, plan of action, SSP) are never edited.
- Phase C3 publishes the site to private, versioned storage in Azure; an
  auditor then receives a single time-limited link to `index.html`, which
  passes its access token on to every document link.

## Gaps are recorded, not hidden

Every weakness is a gap on its control: what it is, what blocks it
(`Planned`, `Budget`, `Organizational`, `Technical`), what it would cost,
which frameworks require it and what would be done. Budget-blocked items are
priced and considered; they appear in the plan of action and the accepted-risk
register.

## Local use

```powershell
pwsh -NoProfile -File compliance/tools/Test-Compliance.ps1
pwsh -NoProfile -File compliance/tools/Build-ComplianceSite.ps1   # -> out/compliance-site/index.html
```

## Phases

| Phase | Scope |
|---|---|
| C1a | This structure, the first controls, every document as a wireframe, the check and the site |
| C1b | Full control lists + NIST's official crosswalks for ISO 27001, CSF 2.0, 800-171 and 800-53 (author mappings removed) |
| C1c | The rest: CIS and SOC 2 (Azure's control metadata), PCI DSS (via NIST's CSF references), HIPAA and FERPA (regulation text), ISO 27017/27018/27701, MCSB |
| C2 | Built-in policy initiatives assigned audit-only, results feed the evidence |
| C3 | Private evidence storage in Azure + publishing from the pipeline |
| C4 | Close technical gaps (drift detection, IaC scanning, retention, alerting, ...) |
| C5 | Organizational documents completed with the owner |
