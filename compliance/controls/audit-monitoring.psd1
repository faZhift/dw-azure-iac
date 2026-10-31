# Audit and accountability (AU), system monitoring (SI-4) and
# continuous monitoring (CA-7).
@{
    Controls = @(
        @{
            Id             = 'AU-2'
            Title          = 'Event logging'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every resource has its own diagnostic setting to Log Analytics, with categories chosen for security value (listed per resource in the logging standard): subscription Activity Log (Administrative, Security, Policy, ServiceHealth, Alert), SQL server auditing (logins and every query batch), Microsoft support operations on SQL, Key Vault audit events, Log Analytics query audit, state-storage writes and deletes, flow-log storage deletes, NSG rule events and flow logs, VNet protection alerts. Performance-only categories are deliberately excluded to keep the signal clean.'
            Evidence       = @('doc:STD-LOGGING', 'repo:terraform/shared/subscription/main.tf', 'repo:terraform/modules/database/main.tf', 'repo:terraform/modules/monitoring/main.tf')
        }
        @{
            Id             = 'AU-5'
            Title          = 'Response to audit logging process failures'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Log Analytics workspaces have daily ingestion caps (cost guard: 0.5 GB dev/test, 1.5 GB prod and platform). If a cap is reached, ingestion stops until the next day - so the log search alert alert-iaclab-log-daily-cap checks all four workspaces (five until test was destroyed, wind-down W-4, 2026-10-31) every 15 minutes (one cross-workspace query) and emails the owner through action group ag-iaclab-owner (owner, 2026-10-07).'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf', 'repo:terraform/shared/subscription/alerts.tf')
        }
        @{
            Id             = 'AU-6'
            Title          = 'Audit record review, analysis and reporting'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Logs are centralized and queryable in Log Analytics (365 days for prod, prod DR and the platform workspace). The free activity-log alert alert-iaclab-security-changes emails the owner on every successful role-assignment, policy-assignment, resource-lock deletion, Key Vault deletion, network-security-rule or diagnostic-setting deletion change in the subscription (owner, 2026-10-07); nightly drift detection flagged changes made outside Terraform from 2026-10-06 to 2026-10-29 (ended for the wind-down; GAP-CA-NIGHTLY), and every merge still re-plans the roots it touches. Log content is reviewed automatically every 15 minutes by alert-iaclab-security-denials (owner, 2026-10-08): failed SQL logins, denied Key Vault secret operations, Azure Policy denials and refused requests to the state and evidence storage, across all four workspaces (five until W-4) - tuned against 14 days of real logs so routine noise (sign-in handshakes, Terraform''s own refresh) does not alert.'
            Evidence       = @('doc:STD-LOGGING', 'repo:terraform/shared/subscription/alerts.tf')
        }
        @{
            Id             = 'AU-8'
            Title          = 'Time stamps'
            Status         = 'Inherited'
            Responsibility = 'Inherited'
            Implementation = 'All log records are time-stamped in UTC by Azure services, which synchronize to Microsoft''s time infrastructure (covered by Microsoft''s ISO 27001 and SOC 2 reports).'
            Evidence       = @('doc:STMT-SHARED-RESP', 'url:https://learn.microsoft.com/azure/security/fundamentals/shared-responsibility', 'url:https://servicetrust.microsoft.com/')
        }
        @{
            Id             = 'AU-9'
            Title          = 'Protection of audit information'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Logs live in Log Analytics workspaces that only Azure RBAC can read or purge; the workspaces and their settings are Terraform-managed, so any change to logging is a reviewed PR. Compliance evidence (dated snapshots of this site) is kept in two storage accounts, stiaclabevidencewus (West US) and stiaclabevidencecnc (Canada Central), each with a 365-day version-level immutability policy (write once, read many; owner''s decision 2026-10-04; Locked since PR 2c, 2026-10-25): a snapshot can''t be changed or deleted during that time by anyone, an Owner included, and the policy itself can''t be shortened or removed. Both accounts are identity-only (no shared keys), CanNotDelete-locked, and log every read, write and delete to log-iaclab-platform-wus. Write-once archives for the logs themselves (2026-10-16): stiaclabarchivewus, stiaclabarchivecnc and stiaclabarchivencus, one per region because Azure Monitor writes only within a resource''s region - geo-redundant, identity-only, firewall Deny, CanNotDelete-locked, 365-day version-level immutability that still lets Azure Monitor append to its hourly files (Locked since PR 2c, 2026-10-25, after a week of verified arrivals; files written while Unlocked, 2026-10-16 to 10-25, keep an unlocked policy), deleted the day after; their own reads and deletes go to log-iaclab-platform-wus. Every production and shared diagnostic setting sends the same categories to its region''s archive (2026-10-16; the Activity Log to West US), so a purged workspace still leaves the write-once copy; the platform workspace got its own Audit setting at the same time.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf', 'repo:terraform/modules/evidence/main.tf', 'repo:terraform/modules/archive/main.tf')
            Gaps           = @(
            )
        }
        @{
            Id             = 'AU-11'
            Title          = 'Audit record retention'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Retention (owner, 2026-10-06): prod, prod DR and the platform workspace (which holds the subscription Activity Log) 365 days, all instantly searchable - meets PCI DSS 10.5.1 (12 months, last 3 immediately available); dev and test 30 days; raw NSG flow-log files 365 days for prod and prod DR (CIS Azure: more than 90 days) and 7 days for dev/test, their traffic analytics summaries 365 days in the workspace. Compliance evidence snapshots: 365 days, immutable, in two regions.'
            Evidence       = @('repo:terraform/environments/prod/main.tf', 'repo:terraform/shared/wus/main.tf', 'repo:terraform/modules/evidence/main.tf', 'doc:STD-RETENTION')
        }
        @{
            Id             = 'AU-12'
            Title          = 'Audit record generation'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Audit generation is part of each resource''s Terraform definition (its diagnostic setting sits next to the resource), so a resource cannot be deployed through the pipeline without its logging. The completeness check fails a PR that adds an unmapped resource type.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/modules/database/main.tf', 'repo:compliance/resource-map.psd1')
        }
        @{
            Id             = 'SI-4'
            Title          = 'System monitoring'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'NSG flow logs with traffic analytics, VNet protection alerts, SQL auditing and the Activity Log feed Log Analytics; Microsoft Defender for Cloud''s free posture management scores the environment against the Microsoft Cloud Security Benchmark.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'doc:STD-LOGGING')
            Gaps           = @(
                @{ Id = 'GAP-SI-THREAT-DETECTION'; Description = 'No threat detection on data services (anomalous SQL access, SQL injection, Key Vault/storage anomalies).'; Blocker = 'Budget'; Cost = 'Defender for SQL about $15/server/month; Defender for Key Vault and Storage extra (estimates to verify)'; RequiredBy = @('PCI-DSS', 'HIPAA', 'NIST-800-53'); Remediation = 'Would enable Microsoft Defender for SQL on the prod server (and Key Vault/Storage) with alerts to the owner. Compensating: SQL auditing of every login and query; failed logins and denied Key Vault secret access alert the owner within 15 minutes (alert-iaclab-security-denials).' }
            )
        }
        @{
            Id             = 'CA-7'
            Title          = 'Continuous monitoring'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Ten Microsoft built-in regulatory-compliance initiatives are assigned to the subscription in report-only mode (CIS Azure v2.0.0, NIST CSF 2.0, ISO/IEC 27001:2022, 27002:2022, 27017:2015, NIST SP 800-53 Rev. 5, 800-171 Rev. 3, SOC 2 Type 2, PCI DSS v4.0.1, HITRUST/HIPAA): Azure Policy evaluates every resource against them continuously, at no cost. The Microsoft Cloud Security Benchmark is assessed by Defender for Cloud (free tier). Every merge re-plans the affected Terraform roots and regenerates this compliance evidence. From 2026-10-06 to 2026-10-29 a scheduled run also planned every root at 07:00 UTC each night and applied nothing, so any difference between Azure and the code (a portal or CLI change, a deletion) failed the run and named the root and resources (drift detection, phase C4); the last one (#20261029.5) found no drift, 100% policy compliance and 6 of 6 checks passed. It ended for the wind-down (W-1, ADR-0016: the $100 credit), so drift is now found only in the roots a merge re-plans (GAP-CA-NIGHTLY). After every deploy, the Publish Evidence stage exports each assignment''s results (non-compliant resources and policies, by framework section) into GEN-POLICY and stores the whole site as a dated, immutable snapshot in two regions, so results over time are kept for a year. Every report-only and deny assignment, and Defender for Cloud''s ASC Default, is at 100% compliant or exempt (2026-10-15), so any change is news: an hourly alert (alert-iaclab-policy-noncompliant) asks Azure Resource Graph for any resource that is non-compliant and not exempt and emails the owner, at most once a day while it lasts; and every failed pipeline run emails the owner (Azure DevOps subscription "A build fails").'
            Evidence       = @('repo:terraform/shared/subscription/main.tf', 'policy:pa-iaclab-audit-* (10 assignments)', 'repo:azure-pipelines.yml', 'repo:compliance/tools/Export-PolicyResults.ps1', 'doc:GEN-POLICY', 'doc:GEN-EVIDENCE', 'repo:terraform/shared/subscription/alerts.tf', 'repo:docs/design-wind-down.md')
            Gaps           = @(
                @{ Id = 'GAP-CA-NIGHTLY'; Description = 'No scheduled drift detection since 2026-10-29: a change made outside Terraform is found only when a merge re-plans the root it touched, and the nightly checks (state replicas, legal holds, disposed matters, policy findings, SQL firewall rules) and the public posture no longer run. Azure Policy, Defender for Cloud and the policy alert still measure continuously.'; Blocker = 'Budget'; Cost = 'About $4 to $5 a month in agent time (a 30-minute run every night), against a $100 credit for 12 months'; RequiredBy = @('NIST-800-53', 'SOC2', 'PCI-DSS'); Remediation = 'Restore the schedules block in scripts/generate-pipeline.py (kept there as a comment); the scheduled-only jobs are dormant, not removed. Compensating: every merge re-plans the roots it touches, and humans have no standing write access to change Azure outside the pipeline.' }
            )
        }
    )
}
