# Synthetic matter data

Every document here is **synthetic**: written for this lab, about
fictional companies, people and events. Nothing was copied from a real
case, record or person. DW Security Services, LLC and every client below
are fictional (ISMS-SCOPE, STMT-REAL-SIMULATED).

The documents exist so the review platform (stage 07,
`docs/design-stage-07-review-platform.md`) has something real-looking to
protect: each matter carries the kinds of data that bring a specific
compliance standard into scope, so every framework in the catalog is
justified by data the platform actually holds.

## The matters

| Matter | Client (fictional) | Case | Data that drives compliance | Frameworks it justifies |
|---|---|---|---|---|
| `dw-2026-0001` | Mercyvale Health System | Whistleblower (False Claims Act) suit over billing codes | **Protected health information**: patients' diagnoses, procedures, record numbers, insurance IDs | **HIPAA** (DW as business associate under a BAA); ISO/IEC 27018 |
| `dw-2026-0002` | Mercyvale Health System | Employee's disability-accommodation claim | **Employee personal data and health information held as an employer** (not HIPAA: employment records are excluded), payroll data, Social Security numbers | **ISO/IEC 27701** and **27018** (PII processor), NIST 800-53 privacy controls; a second matter for the same client, so the client attorney sees two matters and each reviewer one |
| `dw-2026-0003` | Corvane Retail Group | Class action after a payment-card breach | **Cardholder data** found in collected logs; customers' personal data, some in the EU | **PCI DSS** (cardholder data handled in review); ISO/IEC 27701 (EU data subjects); ISO/IEC 27018 |
| `dw-2026-0004` | Kestrel Ridge University | Former student's suit over a disciplinary hearing | **Education records**: disciplinary file, transcript, financial aid | **FERPA** (DW as the university's contractor under the school-official exception) |
| `dw-2026-0005` | Larchmont Biotherapeutics | Trade-secret theft by a departing scientist | **Trade secrets under a protective order** ("Attorneys' Eyes Only"); employee data | **SOC 2** confidentiality criteria; ISO/IEC 27001 information classification |
| `dw-2026-0006` | Halcyon Aerostructures | Subcontract dispute with a defense prime contractor | **Controlled Unclassified Information** and export-controlled technical data | **NIST SP 800-171** (CUI; DFARS 252.204-7012); NIST 800-53 |

The platform-wide frameworks - ISO/IEC 27001 and 27017, the CIS Azure
benchmarks, NIST CSF, NIST 800-53, the Microsoft cloud security
benchmark - apply to all of them: they are about how the platform is run,
not what one matter holds.

`dev/dw-2026-9001` is dev's canary matter: two harmless documents that
exist to prove the legal hold and disposition path before production
has any matter (PRs 07-5 and 07-6).

## Rules every document follows

The check `check-synthetic.py` enforces them on every file:

| Data | Only |
|---|---|
| Every document | Starts with the line `[SYNTHETIC - DW Security Services lab ...]` |
| Email addresses | Domains under `.example`, the top-level domain reserved for examples (RFC 2606) |
| Phone numbers | `555-0100` to `555-0199`, the range reserved for fiction |
| Social Security numbers | `987-65-4320` to `987-65-4329`, the range the Social Security Administration reserves for advertising - never issued to anyone |
| Card numbers | Payment brands' published test numbers (Luhn-valid, never issued) |
| Record, member and student numbers | Prefixed `SYN` |
| Web addresses | Under `.example` |

## Layout

```
matters/<matter id>/matter.json        the matter: client, case, custodians, data classes, documents
matters/<matter id>/documents/*.txt    the documents (emails, memos, notes, letters, reports)
matters/<matter id>/documents/*.csv    data extracts (claims, payroll, transactions, grades, logs)
dev/<matter id>/...                    the same, for dev's canary matter
manifest.sha256                        SHA-256 of every document, written by check-synthetic.py
```

The SHA-256 of each document is its fingerprint from here on: the
pipeline loads the files unchanged, the auditor sees the hashes, and a
production records the hash of every file it contains.
