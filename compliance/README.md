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
publication.psd1     what the site's public edition may show (AC-22, ADR-0015)
tools/               Test-Compliance.ps1 (the check), Build-ComplianceSite.ps1,
                     Test-PublicEdition.ps1 (the public edition's leak check),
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
- Phase C3 publishes the site to private, immutable storage in Azure; an
  auditor then receives a single time-limited link to `index.html`, which
  passes its access token on to every document link.

## Evidence storage

An auditor doesn't test the system as it is today: they sample points in
time across the audit period (a SOC 2 Type II covers 6-12 months; PCI
DSS and ISO 27001 cycles are annual). The pipeline artifact above is
deleted with its run after 30 days (Azure DevOps retention), any project
administrator can delete it, and an auditor would need an account in the
project to see it. So each deploy's site is also kept as a dated
**snapshot** (`<date>-build<id>-<commit>/`) in two storage accounts:

| | West US | Canada Central |
|---|---|---|
| Account | `stiaclabevidencewus` | `stiaclabevidencecnc` |
| Container | `compliance-evidence` | `compliance-evidence` |

- **Immutable for 365 days** (write once, read many; PCI DSS's audit-
  history minimum): nobody, including an Owner, can change or delete a
  snapshot during that time. The policy is Locked (PR 2c, 2026-10-25),
  so it can be extended but never shortened or removed.
- **Two regions, uploaded separately**, so publishing and auditor access
  survive either region being down.
- **Every read is logged** (StorageRead to `log-iaclab-platform-wus`), so
  you can see exactly which pages an auditor opened.
- **Access is identity-only**: no shared keys. An auditor link is a
  read-only user-delegation link signed with the owner's identity, valid
  at most 7 days.
- **Network: Deny** (stage 08f): only the pipeline's agent subnets, the
  owner's PC, trusted Azure services and - during an engagement - the
  auditors' own addresses reach the accounts at all.

### Giving an auditor access

1. Ask the auditor for the public IPv4 address (or range) they will read
   from. Their network team knows it; `https://api.ipify.org` shows it
   from their browser.
2. **Pipelines → Library → `vg-iaclab-contacts`**: set the secret
   **`AUDITOR_IP_ADDRESSES`** to it - several separated by commas, a range
   as `203.0.113.0/24` (not `/31` or `/32`: write a single address without
   a prefix). Never in the repository: auditors' addresses are personal
   data.
3. **Run pipeline** on `main` with **Run all chains, whatever changed**,
   and approve the **Shared West US** and **Shared Canada Central** gates
   (the other plans show no changes). Both evidence accounts now admit
   the auditor.
4. Run `scripts/New-AuditorLink.ps1` (it warns if no auditor address is
   admitted) and send the link. Every page they open is logged.
5. **When the engagement ends**: set `AUDITOR_IP_ADDRESSES` back to
   `none`, run the pipeline the same way, and if any link is still valid,
   revoke it (`az storage account revoke-delegation-keys`, see the
   script's header).

The storage is module
[`terraform/modules/evidence`](../terraform/modules/evidence/README.md).

**Publishing (pipeline stage "Publish Evidence").** After every deploy to
main, the stage exports the Azure Policy results of the ten report-only
assignments (`compliance/tools/Export-PolicyResults.ps1`), rebuilds the
site with them (document GEN-POLICY, plus the raw `policy-results.json`),
and uploads it to both accounts as `<date>-build<id>-<commit>/`. A region
declared in `regions-down.txt` is skipped; if one upload fails the run is
"succeeded with issues", and only a failure in both regions fails the
stage. It runs after every apply, so it never blocks a deploy.

**Giving an auditor access:**

```powershell
pwsh -NoProfile -File scripts/New-AuditorLink.ps1               # newest snapshot, West US, 7 days
pwsh -NoProfile -File scripts/New-AuditorLink.ps1 -Region cnc   # the Canada Central copy
```

It prints one link to `index.html`, signed with your Entra ID identity,
read-only, valid up to 7 days (Azure's maximum). Every page passes the
link's token on to every document link, so it opens the whole site. It can
read every snapshot in the container, not only the newest. Every page the
auditor opens is logged (StorageRead). Revoking all outstanding links for
an account at once: `az storage account revoke-delegation-keys` (in the
script's header; a break-glass, your decision).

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
pwsh -NoProfile -File compliance/tools/Build-ComplianceSite.ps1 -OutDir out/site-public -Edition Public
pwsh -NoProfile -File compliance/tools/Test-PublicEdition.ps1 -SiteDir out/site-public   # exit 1 on a leak
```

## Phases

| Phase | Scope |
|---|---|
| C1a | This structure, the first controls, every document as a wireframe, the check and the site |
| C1b | Full control lists + NIST's official crosswalks for ISO 27001, CSF 2.0, 800-171 and 800-53 (author mappings removed) |
| C1c | Part 1: HIPAA (NIST crosswalk), MCSB v2 (Microsoft's), SOC 2 and partial PCI DSS (two hops), FERPA (author). Part 2: CIS Azure, ISO 27017/27018/27701 |
| C2 | Built-in policy initiatives assigned audit-only, results feed the evidence |
| C3 | Private evidence storage in Azure + publishing from the pipeline |
| C4 | Close technical gaps (drift detection, IaC scanning, retention, alerting, ...) |
| C5 | Organizational documents completed with the owner |
