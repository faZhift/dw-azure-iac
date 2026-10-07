# Data retention and disposal standard

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## Requirements to reconcile (phase C5)
| Data | Minimum | Source |
|---|---|---|
| Audit logs | 12 months (3 immediately available) | PCI DSS |
| Security documentation (policies, risk analyses) | 6 years | HIPAA |
| FERPA disclosure records | As long as the education record | FERPA |
| Database backups | 7 days point-in-time (Basic maximum); prod long-term: weekly kept 4 weeks, monthly kept 12 months | Business need; owner, 2026-10-07 |

## Settled so far

| Data | Kept | Decided |
|---|---|---|
| Compliance evidence snapshots (this site, per deploy) | 365 days, immutable (write once, read many), in two regions | Owner, 2026-10-04 (phase C3): PCI DSS's 12 months |
| Audit logs (Log Analytics: prod, prod DR, platform incl. the Activity Log) | 365 days, all instantly searchable | Owner, 2026-10-06 (phase C4): PCI DSS 10.5.1 |
| Raw NSG flow-log files, prod and prod DR | 365 days | Owner, 2026-10-06 (phase C4): CIS Azure, more than 90 days |
| Dev and test logs; their raw flow-log files | 30 days (flow logs 7) | No audit evidence |

The snapshots are copies. The policies, procedures and documents they are
generated from live in the git repository, whose history is never
rewritten, so HIPAA's 6 years for security documentation is met by the
repository. ☐ Confirm in C5 whether evidence snapshots themselves need
longer than 365 days (an Unlocked policy can be extended by PR).

Log workspace retention and database backups are aligned (phase C4, 2026-10-07).
