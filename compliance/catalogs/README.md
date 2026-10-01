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
| `CIS-AZURE.json` | CIS Microsoft Azure Foundations Benchmark v6.0.0 + the in-use sections of the Database Services (9: Azure SQL Database) and Storage Services (10: Blob, 16: Storage Accounts) benchmarks v2.0.0 | 165 recommendations (127 + 8 + 30), CIS titles (CC BY-NC-SA 4.0); service IDs prefixed `DB-` and `ST-` | **Two hops, both CIS's**: the CIS Controls v8 safeguards each recommendation cites, then CIS's CIS Controls v8.1 to 800-53 mapping. Every citation is checked against CIS's safeguard title |
| `ISO27017.json` | ISO/IEC 27017:2015 (ITU-T X.1631) | all 121: 114 ISO/IEC 27002:2013 controls + 7 cloud CLD controls, own names | **Two hops via Azure Policy** (Microsoft's ISO 27017 and ISO 27001:2013 initiatives); the 7 CLD controls by the author |
| `ISO27701.json` | ISO/IEC 27701:2019 | the 49 Annex A (controller) and Annex B (processor) controls, own names | **Two hops**: Microsoft's 27701 to Privacy Framework crosswalk, then NIST's Privacy Framework to 800-53 (47) |

Not catalogued: **ISO/IEC 27018** (current edition 2025) - no free edition
exists; recorded as the budget gap GAP-PT-ISO27018-TEXT with what would be done.

## Editions (is each catalog on the newest edition?)

Every catalog carries an `edition` record, written from `EDITIONS` in
`../tools/import_framework_catalogs.py`: the edition catalogued, the newest
the publisher has released, a link to the publisher's page that shows it,
`checked` (the date a person last looked), `current`, and for a superseded
edition the `gap` that tracks the upgrade. Every generated page shows it, and
the index marks each framework "current edition" or "superseded edition".

The completeness check enforces the owner's rules: a superseded edition must
name an open gap, and the review is due every **365 days** (every **180** for
a superseded edition), as a warning. Only at **730 days** does it fail the
pipeline, so a lapsed review never blocks an urgent infrastructure PR.

Review of 2026-09-30:

| Catalog | Catalogued | Newest | Status |
|---|---|---|---|
| CIS-AZURE | v2.0.0, moved to Foundations v6.0.0 + service sections in C1d part 2 | v6.0.0 (2026-04-19) | current |
| ISO27017 | 2015 (ITU-T X.1631 07/2015, free) | 2026 (and X.1631 12/2025), sold only | superseded - GAP-PL-ISO27017-2026 (budget) |
| ISO27701 | 2019 | 2025 (standalone; Annex A restructured), sold only | superseded - GAP-PT-ISO27701-2025 (budget) |
| the other 9 | | | current (MCSB v2 is still a public preview; HIPAA's proposed Security Rule is not final) |

Azure Policy often lags the publishers: it measures CIS Foundations v2.0.0
while the catalog follows v6.0.0 (Azure's newest CIS initiative, v3.0.0, is
published only in part), and ISO 27017 2015.

To review: read each publisher's page, update `latest`/`current`/`checked`
(and add or close the gap), re-run the importer and open a PR. The diff of the
`edition` blocks is the record of the review.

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

- CIS: four lock recommendations (Foundations 9.3.9, 9.3.10; ST-16.14,
  ST-16.15) cite the whole CIS Control 3 rather than a safeguard, and one
  (ST-16.1.1) is marked by CIS "Explicitly Not Mapped". They get no hub, so
  they show "needs a direct assessment". Mapping them to all 32 controls of
  Control 3's safeguards would credit locks with unrelated encryption and
  logging evidence; CIS's own methodology leans to under-mapping (owner's
  decision 2026-09-30). The four lock recommendations were then assessed
  directly: CM-5 claims them with an evidenced `Mappings` entry (locks
  added 2026-09-30).
- The CIS spreadsheet stores safeguard numbers as decimals (4.10 reads as
  4.1); the importer numbers safeguards by their order and verifies each
  against the stored value and against each benchmark's citation titles.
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
   (Python 3; standard library plus PyMuPDF for the PDF sources: PCI DSS, ITU-T X.1631, CIS). It fails loudly if a source changed
   shape: a count that doesn't match, or an unknown ISO element.
3. Run `pwsh -NoProfile -File compliance/tools/Test-Compliance.ps1`, then
   open a PR. The diff shows exactly which controls, titles, mappings and
   hashes changed.
