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
            Implementation = 'Log Analytics workspaces have daily ingestion caps (cost guard: 0.5 GB dev/test, 1.5 GB prod and platform). If a cap is reached, ingestion stops until the next day - so the log search alert alert-iaclab-log-daily-cap checks all five workspaces every 15 minutes (one cross-workspace query) and emails the owner through action group ag-iaclab-owner (owner, 2026-10-07).'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf', 'repo:terraform/shared/subscription/alerts.tf')
        }
        @{
            Id             = 'AU-6'
            Title          = 'Audit record review, analysis and reporting'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Logs are centralized and queryable in Log Analytics (365 days for prod, prod DR and the platform workspace). The free activity-log alert alert-iaclab-security-changes emails the owner on every successful role-assignment, policy-assignment, resource-lock deletion, Key Vault deletion, network-security-rule or diagnostic-setting deletion change in the subscription (owner, 2026-10-07); nightly drift detection flags changes made outside Terraform.'
            Evidence       = @('doc:STD-LOGGING', 'repo:terraform/shared/subscription/alerts.tf')
            Gaps           = @(
                @{ Id = 'GAP-AU-REVIEW'; Description = 'Control-plane security changes are alerted (free activity-log alert), but log content is not reviewed automatically: failed logins, SQL audit events, Key Vault data access and policy denials raise nothing.'; Blocker = 'Planned'; Cost = 'Free option: activity-log alerts ($0). Full option: Microsoft Sentinel at this log volume, a few dollars/month (estimate to verify)'; RequiredBy = @('PCI-DSS', 'HIPAA', 'SOC2', 'ISO27001', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Free activity-log alerts done (2026-10-07). Next: log search alerts on failed logins and Key Vault access, or Microsoft Sentinel analytics rules if the owner approves the cost. PCI 10.4.1 expects daily automated review.' }
            )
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
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Logs live in Log Analytics workspaces that only Azure RBAC can read or purge; the workspaces and their settings are Terraform-managed, so any change to logging is a reviewed PR. Compliance evidence (dated snapshots of this site) is kept in two storage accounts, stiaclabevidencewus (West US) and stiaclabevidencecnc (Canada Central), each with a 365-day version-level immutability policy (write once, read many; Unlocked state, owner''s decision 2026-10-04): no one, including an Owner, can change or delete a snapshot during that time. Both accounts are identity-only (no shared keys), CanNotDelete-locked, and log every read, write and delete to log-iaclab-platform-wus.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf', 'repo:terraform/modules/evidence/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AU-IMMUTABLE'; Description = 'No immutable (write-once) copy of audit logs; an Owner could purge data.'; Blocker = 'Planned'; Cost = 'Cents/month (export to immutable blob storage; estimate to verify)'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Export security tables to a storage account with a time-based immutability policy; phase C4.' }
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
                @{ Id = 'GAP-SI-THREAT-DETECTION'; Description = 'No threat detection on data services (anomalous SQL access, SQL injection, Key Vault/storage anomalies).'; Blocker = 'Budget'; Cost = 'Defender for SQL about $15/server/month; Defender for Key Vault and Storage extra (estimates to verify)'; RequiredBy = @('PCI-DSS', 'HIPAA', 'NIST-800-53'); Remediation = 'Would enable Microsoft Defender for SQL on the prod server (and Key Vault/Storage) with alerts to the owner. Compensating: SQL auditing of every login and query, reviewed via alert rules (GAP-AU-REVIEW).' }
            )
        }
        @{
            Id             = 'CA-7'
            Title          = 'Continuous monitoring'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Ten Microsoft built-in regulatory-compliance initiatives are assigned to the subscription in report-only mode (CIS Azure v2.0.0, NIST CSF 2.0, ISO/IEC 27001:2022, 27002:2022, 27017:2015, NIST SP 800-53 Rev. 5, 800-171 Rev. 3, SOC 2 Type 2, PCI DSS v4.0.1, HITRUST/HIPAA): Azure Policy evaluates every resource against them continuously, at no cost. The Microsoft Cloud Security Benchmark is assessed by Defender for Cloud (free tier). Every merge re-plans the affected Terraform roots and regenerates this compliance evidence; and every night at 07:00 UTC a scheduled run plans every root and applies nothing, so any difference between Azure and the code (a portal or CLI change, a deletion) fails the run and names the root and resources (drift detection, phase C4, owner 2026-10-06). After every deploy, the Publish Evidence stage exports each assignment''s results (non-compliant resources and policies, by framework section) into GEN-POLICY and stores the whole site as a dated, immutable snapshot in two regions, so results over time are kept for a year.'
            Evidence       = @('repo:terraform/shared/subscription/main.tf', 'policy:pa-iaclab-audit-* (10 assignments)', 'repo:azure-pipelines.yml', 'repo:compliance/tools/Export-PolicyResults.ps1', 'doc:GEN-POLICY', 'doc:GEN-EVIDENCE')
            Gaps           = @(
                @{ Id = 'GAP-CA-NOTIFY'; Description = 'Drift and Azure Policy results are recorded (a failed nightly run, GEN-POLICY in every snapshot) but nothing notifies the owner automatically: a scheduled run emails no one unless the owner subscribes, and a worsening policy result raises no alert.'; Blocker = 'Planned'; Cost = '$0 (an Azure DevOps notification subscription; an Azure Policy activity-log alert is free)'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'NIST-800-53'); Remediation = 'Phase C4 alerting: owner subscribes to failed runs of this pipeline (docs/01-cicd-setup.md, Nightly drift detection); alert on policy compliance changes.' }
            )
        }
    )
}
