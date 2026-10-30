# Logging and monitoring standard

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Rule

Every resource has **its own** diagnostic setting to Log Analytics (never
inherited from a parent), with categories chosen for security value. New
settings and their categories are approved by the system owner before they're
added. Performance telemetry is left out to keep the audit signal clean.

Every **production and shared** setting also sends the same categories to
its region's **write-once archive** (2026-10-16): `stiaclabarchivewus`,
`stiaclabarchivecnc` or `stiaclabarchivencus` - Azure Monitor writes only
within a resource's region; the Activity Log, which has none, goes to West
US. There, nothing can be changed or deleted for 365 days, so an Owner who
purges a workspace can't purge the copy. Dev and test send nothing: they
hold no audit evidence. The archives are key-less; that Azure Monitor
writes to such an account is undocumented, so it was proven first on the
Activity Log (first file 2026-10-16 23:49 UTC, about 35 minutes after the
setting applied).

Platform **metrics** are not exported (every setting has AllMetrics
`enabled = false`). Azure Monitor keeps platform metrics for 93 days at no
cost, which covers operational troubleshooting, and the audit evidence lives
in the 365-day logs. The HITRUST/HIPAA policy assignment is set to match:
its "audit diagnostic setting" check runs with `metricsEnabled = false`
(system owner's decision, 2026-10-08).

## 2. What is logged

| Source | Categories | Destination |
|---|---|---|
| Subscription Activity Log | Administrative, Security, Policy, ServiceHealth, Alert | `log-iaclab-platform-wus` |
| Terraform state storage, all three accounts (blob) | StorageWrite, StorageDelete - each account is the home of one chain's state, so every state write is attributable (the pipeline's copies to the other two regions are logged too) | `log-iaclab-platform-wus` |
| Compliance evidence storage, both accounts (blob) | StorageRead, StorageWrite, StorageDelete - Read records every page an auditor opens and through which signed link; only publishes and auditor visits touch these accounts | `log-iaclab-platform-wus` |
| SQL server (via `master`) | Every category (since 2026-10-14); the audit ones are SQLSecurityAuditEvents (logins and every query, all databases) and DevOpsOperationsAudit (Microsoft support) | environment workspace |
| SQL databases | Every category (since 2026-10-14): Errors, Deadlocks, Blocks, Timeouts, SQLInsights, AutomaticTuning, Query Store and wait statistics - about 0.04 MB in 5 days in dev | environment workspace |
| Key Vault | AuditEvent, AzurePolicyEvaluationDetails | environment workspace |
| Log Analytics workspace (each environment's, and the platform's since 2026-10-16) | Audit (who queried the logs) | the workspace itself |
| Write-once archives (blob) | StorageRead, StorageDelete - who opened archived files (they hold personal data) and any delete attempt; writes are left out, each one is itself the archived file | `log-iaclab-platform-wus` |
| Agent pools, Dev Center, agent VNets and NSGs (tier 0) | ProvisioningLogs; DataplaneAuditEvent, ResourceOperation, AgentHealthStatus, ConnectionEvent, Usage; VMProtectionAlerts; NSG events and rule counters | `log-iaclab-platform-wus` |
| Network security groups | NetworkSecurityGroupEvent, NetworkSecurityGroupRuleCounter | environment workspace |
| Flow-log storage (blob) | StorageDelete | environment workspace |
| Virtual networks | VMProtectionAlerts | environment workspace |
| NSG traffic | Flow logs + traffic analytics | storage + workspace |

## 3. Retention and capacity

| Workspace | Retention | Daily cap |
|---|---|---|
| prod, prod DR, platform | 365 days, all instantly searchable | 1.5 GB |
| dev, test | 30 days | 0.5 GB |
| Write-once archives (copy) | 365 days write-once, then deleted | none - a few MB a month |

Exporting resource logs to storage is billed per gigabyte since
2026-06-15 (about $0.25/GB; the Activity Log is free) - cents a month at
this volume, measured over 7 days of the platform workspace before the
archives were built.

365 days (owner, 2026-10-06) meets PCI DSS 10.5.1: 12 months of history, the last 3 immediately available. Interactive retention for the whole workspace was chosen over 90 days plus archive: at this volume it costs about $0.10/month today (about $1.45/month at 1 GB/month), and old data stays searchable without search jobs. Dev and test stay at 30 days (no audit evidence). NSG flow logs: raw files 365 days for prod and prod DR (CIS Azure: more than 90 days; about $0.03/month) and 7 days for dev and test, in storage; their traffic analytics summaries land in the workspace, so they are kept 365 days too.
A daily cap reached in any workspace emails the owner within 15 minutes (`alert-iaclab-log-daily-cap`, one query across all five; phase C4, 2026-10-07).

## 4. Review

Security-relevant control-plane changes email the owner as they happen
(`alert-iaclab-security-changes`, free): role assignments, policy
assignments, resource-lock deletions, Key Vault deletions, network
security rules and diagnostic-setting deletions - including the
pipeline's own, so every such change is seen. Changes made outside
Terraform are caught by the next plan of their root (the nightly drift run until 2026-10-29). Log content that means
someone was refused - failed SQL logins, denied Key Vault secret
operations, Azure Policy denials, refused state/evidence storage requests
- emails the owner within 15 minutes (`alert-iaclab-security-denials`,
2026-10-08). Measured noise is excluded: Key Vault sign-in handshakes
("Unauthorized") and Terraform's own certificate-contacts reads.

## 5. Related controls

{{control:AU-2}}

{{control:AU-6}}

{{control:AU-11}}

{{control:SI-4}}
