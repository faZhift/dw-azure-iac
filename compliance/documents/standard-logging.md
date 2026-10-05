# Logging and monitoring standard

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

## 1. Rule

Every resource has **its own** diagnostic setting to Log Analytics (never
inherited from a parent), with categories chosen for security value. New
settings and their categories are approved by the system owner before they're
added. Performance telemetry is left out to keep the audit signal clean.

## 2. What is logged

| Source | Categories | Destination |
|---|---|---|
| Subscription Activity Log | Administrative, Security, Policy, ServiceHealth, Alert | `log-iaclab-platform-wus` |
| Terraform state storage, all three accounts (blob) | StorageWrite, StorageDelete - each account is the home of one chain's state, so every state write is attributable (replication's own copies are logged too) | `log-iaclab-platform-wus` |
| Compliance evidence storage, both accounts (blob) | StorageRead, StorageWrite, StorageDelete - Read records every page an auditor opens and through which signed link; only publishes and auditor visits touch these accounts | `log-iaclab-platform-wus` |
| SQL server (via `master`) | SQLSecurityAuditEvents (logins and every query, all databases), DevOpsOperationsAudit (Microsoft support) | environment workspace |
| SQL databases | Errors, Deadlocks | environment workspace |
| Key Vault | AuditEvent | environment workspace |
| Log Analytics workspace | Audit (who queried the logs) | the workspace itself |
| Network security groups | NetworkSecurityGroupEvent, NetworkSecurityGroupRuleCounter | environment workspace |
| Flow-log storage (blob) | StorageDelete | environment workspace |
| Virtual networks | VMProtectionAlerts | environment workspace |
| NSG traffic | Flow logs + traffic analytics | storage + workspace |

## 3. Retention and capacity

| Workspace | Retention | Daily cap |
|---|---|---|
| prod, prod DR, platform | 90 days | 1.5 GB |
| dev, test | 30 days | 0.5 GB |

☐ 365-day retention for security tables (PCI DSS) - phase C4.
☐ Alert when a daily cap is reached - phase C4.

## 4. Review

☐ Automated review and alerting - phase C4.

## 5. Related controls

{{control:AU-2}}

{{control:AU-6}}

{{control:AU-11}}

{{control:SI-4}}
