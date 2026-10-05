# Data retention and disposal standard

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## Requirements to reconcile (phase C5)
| Data | Minimum | Source |
|---|---|---|
| Audit logs | 12 months (3 immediately available) | PCI DSS |
| Security documentation (policies, risk analyses) | 6 years | HIPAA |
| FERPA disclosure records | As long as the education record | FERPA |
| Database backups | ☐ | Business need |

## Settled so far

| Data | Kept | Decided |
|---|---|---|
| Compliance evidence snapshots (this site, per deploy) | 365 days, immutable (write once, read many), in two regions | Owner, 2026-10-04 (phase C3): PCI DSS's 12 months |

The snapshots are copies. The policies, procedures and documents they are
generated from live in the git repository, whose history is never
rewritten, so HIPAA's 6 years for security documentation is met by the
repository. ☐ Confirm in C5 whether evidence snapshots themselves need
longer than 365 days (an Unlocked policy can be extended by PR).

☐ Then align Terraform retention settings (log workspaces, backups, flow logs).
