# Data retention and disposal standard

> **Status: approved** by the system owner, 2026-10-15 (phase C5c). Changed only through pull requests; a retention change to a live resource is made in the same PR as its Terraform change.

## 1. Client matter data (eDiscovery)

Client data follows the **matter**, not a fixed calendar:

| Stage | Rule |
|---|---|
| Intake | Originals stored write-once with their SHA-256 hashes; the matter record holds the client's retention and destruction terms, any legal hold, and residency limits |
| Active matter | Kept while the matter is active and the client's agreement says so |
| **Legal hold** | While a hold applies, **nothing in its scope may be deleted or altered** by anyone, including the operator: enforced with Azure Blob legal holds on the matter's storage (stage 07), placed and released only by reviewed pull request on the client's written instruction |
| Matter close | Within 30 days of the client's written close-out instruction - or the agreement's term - data is returned or destroyed as instructed |
| **Disposition** | Destruction by reviewed PR: storage deleted, database records purged, backups left to expire on their own schedule (no restore without the client's instruction); a **destruction certificate** (matter, what, when, how, hashes of the deletion logs) goes to the client |
| Records kept after close | Chain-of-custody logs, production logs and the destruction certificate - **no document content** - for the longer of 6 years or the client's terms |

## 2. Platform data

| Data | Kept | Source or decision |
|---|---|---|
| Compliance evidence snapshots (this site, per deploy) | 365 days, immutable (write once, read many), in two regions | Owner, 2026-10-04 (phase C3): PCI DSS's 12 months |
| Audit logs (Log Analytics: prod, prod DR, platform incl. the Activity Log) | 365 days, all instantly searchable | Owner, 2026-10-06 (phase C4): PCI DSS 10.5.1 - 12 months, 3 immediately available |
| Write-once copy of those logs, and of Terraform state after every apply (archives `stiaclabarchivewus` / `-cnc` / `-ncus`) | 365 days, unchangeable and undeletable (version-level immutability), deleted the day after | Owner, 2026-10-16; Locked 2026-10-25 (PR 2c): an Owner who can purge a workspace or state can't reach the copy, or shorten its policy |
| Raw NSG flow-log files, prod and prod DR | 365 days | Owner, 2026-10-06 (phase C4): CIS Azure, more than 90 days |
| Dev and test logs; their raw flow-log files | 30 days (flow logs 7) | No audit evidence |
| Database backups | 7 days point-in-time; prod long-term: weekly kept 4 weeks, monthly kept 12 months | Owner, 2026-10-07 |
| Security documentation (policies, risk analyses, this standard) | Git history, never rewritten - indefinitely | HIPAA: 6 years (45 CFR 164.316(b)(2)) |
| FERPA disclosure logs we keep for schools | As long as the matter's records exist, and at least as section 1's "records kept after close" | 34 CFR 99.32 ({{link:FERPA-HANDLING}}) |
| Incident records and tabletop exercises | Git history (`compliance/incidents/`) - indefinitely | {{link:PLAN-IR}} |

The evidence snapshots are copies: the policies, procedures and documents
they are generated from live in the git repository, so 365 days of
snapshots is enough (decided 2026-10-15). Log workspace retention and
database backups are aligned (phase C4, 2026-10-07).

## 3. Disposal of media and accounts

All storage is Microsoft's: disk sanitization at the end of life is
inherited ({{link:STMT-PHYSICAL}}). User access to a matter ends at matter
close; reviewer accounts are disabled when an engagement ends and deleted
after 1 year ({{link:REG-PROCESSING}}).
