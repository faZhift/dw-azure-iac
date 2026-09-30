# Framework catalogs (generated - do not edit by hand)

The control list of each framework, with a crosswalk from every control to
NIST SP 800-53 Rev. 5 attached. Each catalog says how trustworthy its
crosswalk is: the publisher's or NIST's own (best), Microsoft's, **two hops**
through another framework, or the **author's judgement**. The last two are
labelled on every control (`via`) and on every generated page. The site generator and the completeness check read these
files to show every framework control (not only the ones this environment
happens to address) and to compute each one's status from the 800-53
controls it maps to.

| File | Framework | Controls | Crosswalk to 800-53 (the `hub` field) |
|---|---|---|---|
| `NIST-800-53.json` | NIST SP 800-53 Rev. 5.2.0 | 1014 active controls and enhancements | Each maps to itself |
| `NIST-800-171.json` | NIST SP 800-171 Rev. 3 | 97 requirements | The source controls NIST lists for each requirement |
| `NIST-CSF.json` | NIST Cybersecurity Framework 2.0 | 106 subcategories | NIST's CSF 2.0 Reference Tool informative references |
| `ISO27001.json` | ISO/IEC 27001:2022 | 30 clauses (4-10) + 93 Annex A controls | NIST's 800-53 to ISO/IEC 27001:2022 crosswalk (OLIR - Online Informative References - reference 155) |
| `HIPAA.json` | HIPAA Security Rule + Breach Notification Rule | 69 standards and implementation specifications (from NIST SP 800-66 Rev. 2; required/addressable marked) + 6 breach sections | NIST's HIPAA Security Rule to 800-53 crosswalk (OLIR 110); breach sections by the author |
| `MCSB.json` | Microsoft cloud security benchmark v2 | 81 controls in 12 domains | Microsoft's own mapping on each control page (16 controls publish none) |
| `SOC2.json` | SOC 2 (2017 Trust Services Criteria, 2022 points of focus) | all 61 criteria, own short names (IDs match Azure's SOC 2 initiative) | **AICPA's own** mapping to 800-53 Rev. 5 (12 criteria AICPA marks as having no 800-53 counterpart) |
| `PCI-DSS.json` | PCI DSS v4.0.1 | all 280 requirements, numbers taken from the standard (owner-downloaded; numbering checked for gaps) | **Two hops**, through CSF 2.0 and MCSB v2 (165 requirements); the rest need a direct assessment |
| `FERPA.json` | FERPA (34 CFR Part 99) | 9 provisions a system must support | **Author's judgement** (no published crosswalk exists) |
| `CIS-AZURE.json` | CIS Microsoft Azure Foundations Benchmark v2.0.0 | all 151 recommendations, CIS titles (CC BY-NC-SA 4.0), from Azure Policy metadata | **Two hops via Azure Policy**: shared policy definitions in Microsoft's CIS and 800-53 initiatives (55); the rest need a direct assessment |
| `ISO27017.json` | ISO/IEC 27017:2015 (ITU-T X.1631) | all 121: 114 ISO/IEC 27002:2013 controls + 7 cloud CLD controls, own names | **Two hops via Azure Policy** (Microsoft's ISO 27017 and ISO 27001:2013 initiatives); the 7 CLD controls by the author |
| `ISO27701.json` | ISO/IEC 27701:2019 | the 49 Annex A (controller) and Annex B (processor) controls, own names | **Two hops**: Microsoft's 27701 to Privacy Framework crosswalk, then NIST's Privacy Framework to 800-53 (47) |

Not catalogued: **ISO/IEC 27018** - no free edition exists; recorded as the
budget gap GAP-PT-ISO27018-TEXT with what would be done. **Editions:** the
ISO 27017, ISO 27701 and CIS catalogs follow the editions Azure Policy
measures (27017:2015, 27701:2019, CIS v2.0.0); newer editions exist or may
exist and are reviewed separately.

Every file records its sources: publisher, URL, version, the date retrieved
and the file's **SHA-256**, so anyone can prove a catalog was built from the
untampered original. (NIST's page for the ISO crosswalk labels its published
hash "SHA3-256"; it is actually the SHA-256, and it matches.)

**Copyright.** NIST publications are US Government works in the public
domain, so their titles are included. ISO's control titles are copyrighted:
`ISO27001.json` uses this project's own short names, and an auditor brings
their own copy of the standard.

**Known limits, kept visible rather than papered over**

- PCI's crosswalk is two hops (no free publisher mapping to 800-53 exists).
  The standard itself (PCI SSC licence agreement) is downloaded by the owner;
  only requirement numbers are used in the catalog.
  Reading it exposed three MCSB v2 citations of numbers that are not in
  v4.0.1 (2.4.1, 2.4.2, 10.8.1); the importer drops such citations.
- AICPA's SOC 2 mapping needs a free AICPA account, so the owner downloads it
  for a refresh.
- Microsoft's MCSB v2 still cites some 800-53 enhancements NIST has
  withdrawn (e.g. AU-2(1), SA-12); the importer drops them and says so.
- NIST's SP 800-66 dataset repeats some specifications as child text nodes
  (`...(B).1`); the importer skips them and checks the result against HHS's
  published totals (18 standards and 36 implementation specifications in
  164.308-164.312).

- NIST's crosswalk maps nothing to ISO 6.3, A.7.6 and A.8.34. They appear as
  "needs a direct assessment" until a catalog control claims them with an
  author `Mappings` entry (see `../controls/README.md`).
- A crosswalk says two controls are related, not equivalent (NIST's own
  caveat). The status shown is evidence for an auditor, not a verdict.
- Matching is exact: a framework control that maps to the enhancement
  `AC-2(3)` gets no credit from the base control `AC-2`.

## Refreshing (when a publisher releases a new version)

Every source file is committed in `../sources/` (see its README), and the
completeness check re-hashes each one on every PR against the SHA-256 its
catalog recorded. The pipeline never downloads anything.

1. Replace the changed file in `compliance/sources/` with the publisher's new
   version (URLs are in `SOURCES` at the top of
   `../tools/import_framework_catalogs.py`; the MCSB pages go in
   `sources/mcsb2/`, fetched with `Accept: text/markdown`).
2. Run `python compliance/tools/import_framework_catalogs.py`
   (Python 3; standard library plus PyMuPDF for the PCI DSS PDF). It fails loudly if a source changed
   shape: a count that doesn't match, or an unknown ISO element.
3. Run `pwsh -NoProfile -File compliance/tools/Test-Compliance.ps1`, then
   open a PR. The diff shows exactly which controls, titles, mappings and
   hashes changed.
