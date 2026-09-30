# Framework catalogs (generated - do not edit by hand)

The **complete** control list of each framework that has an official,
public crosswalk to NIST SP 800-53 Rev. 5, with that crosswalk attached to
every control. The site generator and the completeness check read these
files to show every framework control (not only the ones this environment
happens to address) and to compute each one's status from the 800-53
controls it maps to.

| File | Framework | Controls | Crosswalk to 800-53 (the `hub` field) |
|---|---|---|---|
| `NIST-800-53.json` | NIST SP 800-53 Rev. 5.2.0 | 1014 active controls and enhancements | Each maps to itself |
| `NIST-800-171.json` | NIST SP 800-171 Rev. 3 | 97 requirements | The source controls NIST lists for each requirement |
| `NIST-CSF.json` | NIST Cybersecurity Framework 2.0 | 106 subcategories | NIST's CSF 2.0 Reference Tool informative references |
| `ISO27001.json` | ISO/IEC 27001:2022 | 30 clauses (4-10) + 93 Annex A controls | NIST's 800-53 to ISO/IEC 27001:2022 crosswalk (OLIR - Online Informative References - reference 155) |

Every file records its sources: publisher, URL, version, the date retrieved
and the file's **SHA-256**, so anyone can prove a catalog was built from the
untampered original. (NIST's page for the ISO crosswalk labels its published
hash "SHA3-256"; it is actually the SHA-256, and it matches.)

**Copyright.** NIST publications are US Government works in the public
domain, so their titles are included. ISO's control titles are copyrighted:
`ISO27001.json` uses this project's own short names, and an auditor brings
their own copy of the standard.

**Known limits, kept visible rather than papered over**

- NIST's crosswalk maps nothing to ISO 6.3, A.7.6 and A.8.34. They appear as
  "needs a direct assessment" until a catalog control claims them with an
  author `Mappings` entry (see `../controls/README.md`).
- A crosswalk says two controls are related, not equivalent (NIST's own
  caveat). The status shown is evidence for an auditor, not a verdict.
- Matching is exact: a framework control that maps to the enhancement
  `AC-2(3)` gets no credit from the base control `AC-2`.

## Refreshing (when NIST publishes a new version)

A person runs this on their PC; the pipeline never downloads anything.

1. Download the five source files named in `SOURCES` at the top of
   `../tools/import_framework_catalogs.py` (their URLs are there) into one
   folder outside the repository.
2. Run `python compliance/tools/import_framework_catalogs.py --sources <folder>`
   (Python 3, standard library only). It fails loudly if a source changed
   shape: a count that doesn't match, or an unknown ISO element.
3. Run `pwsh -NoProfile -File compliance/tools/Test-Compliance.ps1`, then
   open a PR. The diff shows exactly which controls, titles, mappings and
   hashes changed.
