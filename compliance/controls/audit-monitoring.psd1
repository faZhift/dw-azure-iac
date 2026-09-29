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
            Mappings       = @{ 'ISO27001' = @('A.8.15'); 'NIST-CSF' = @('PR.PS-04'); 'NIST-800-171' = @('03.03.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-5'
            Title          = 'Response to audit logging process failures'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Log Analytics workspaces have daily ingestion caps (cost guard: 0.5 GB dev/test, 1.5 GB prod and platform). If a cap is reached, ingestion stops until the next day.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AU-CAP-ALERT'; Description = 'No alert when a daily cap is reached - security logs could be silently dropped for the rest of the day.'; Blocker = 'Planned'; Cost = 'About $0.10/month (one log-search alert rule; estimate to verify)'; RequiredBy = @('PCI-DSS', 'NIST-800-53', 'NIST-800-171', 'SOC2'); Remediation = 'Alert on the workspace "daily cap reached" operation to the owner; phase C4.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.15'); 'NIST-CSF' = @('PR.PS-04'); 'NIST-800-171' = @('03.03.04') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-6'
            Title          = 'Audit record review, analysis and reporting'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Logs are centralized and queryable in Log Analytics, but nothing reviews them automatically yet.'
            Evidence       = @('doc:STD-LOGGING')
            Gaps           = @(
                @{ Id = 'GAP-AU-REVIEW'; Description = 'No automated review or alerting on security events (role changes, failed logins, policy denials, Key Vault access).'; Blocker = 'Planned'; Cost = 'Free option: activity-log alerts ($0). Full option: Microsoft Sentinel at this log volume, a few dollars/month (estimate to verify)'; RequiredBy = @('PCI-DSS', 'HIPAA', 'SOC2', 'ISO27001', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Phase C4: free activity-log alerts first; Sentinel analytics rules if the owner approves the cost. PCI 10.4.1 expects daily automated review.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.15', 'A.8.16'); 'NIST-CSF' = @('DE.AE-02', 'DE.AE-03'); 'NIST-800-171' = @('03.03.05') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-8'
            Title          = 'Time stamps'
            Status         = 'Inherited'
            Responsibility = 'Inherited'
            Implementation = 'All log records are time-stamped in UTC by Azure services, which synchronize to Microsoft''s time infrastructure (covered by Microsoft''s ISO 27001 and SOC 2 reports).'
            Evidence       = @('doc:STMT-SHARED-RESP')
            Mappings       = @{ 'ISO27001' = @('A.8.17'); 'NIST-CSF' = @('PR.PS-04'); 'NIST-800-171' = @('03.03.07') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-9'
            Title          = 'Protection of audit information'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Logs live in Log Analytics workspaces that only Azure RBAC can read or purge; the workspaces and their settings are Terraform-managed, so any change to logging is a reviewed PR.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/shared/wus/main.tf')
            Gaps           = @(
                @{ Id = 'GAP-AU-IMMUTABLE'; Description = 'No immutable (write-once) copy of audit logs; an Owner could purge data.'; Blocker = 'Planned'; Cost = 'Cents/month (export to immutable blob storage; estimate to verify)'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Export security tables to a storage account with a time-based immutability policy; phase C4.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.15'); 'NIST-CSF' = @('PR.PS-04', 'PR.DS-01'); 'NIST-800-171' = @('03.03.08') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-11'
            Title          = 'Audit record retention'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Retention: prod, prod DR and the platform workspace 90 days; dev and test 30 days; NSG flow logs 30 days (prod) and 7 days (dev/test).'
            Evidence       = @('repo:terraform/environments/prod/main.tf', 'repo:terraform/shared/wus/main.tf', 'doc:STD-RETENTION')
            Gaps           = @(
                @{ Id = 'GAP-AU-RETENTION'; Description = 'Audit logs are kept 90 days; PCI DSS requires 12 months (3 months immediately available).'; Blocker = 'Planned'; Cost = 'Under $1/month at this volume (retention beyond the included 31 days is about $0.10/GB/month; estimate to verify)'; RequiredBy = @('PCI-DSS', 'SOC2', 'HIPAA'); Remediation = 'Raise security-relevant tables to 365 days (archive tier after 90) in phase C4.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.8.15', 'A.5.33'); 'NIST-CSF' = @('PR.PS-04'); 'NIST-800-171' = @('03.03.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AU-12'
            Title          = 'Audit record generation'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Audit generation is part of each resource''s Terraform definition (its diagnostic setting sits next to the resource), so a resource cannot be deployed through the pipeline without its logging. The completeness check fails a PR that adds an unmapped resource type.'
            Evidence       = @('repo:terraform/modules/monitoring/main.tf', 'repo:terraform/modules/database/main.tf', 'repo:compliance/resource-map.psd1')
            Mappings       = @{ 'ISO27001' = @('A.8.15'); 'NIST-CSF' = @('PR.PS-04'); 'NIST-800-171' = @('03.03.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.8.16'); 'NIST-CSF' = @('DE.CM-01', 'DE.CM-09'); 'NIST-800-171' = @('03.14.06') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CA-7'
            Title          = 'Continuous monitoring'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Ten Microsoft built-in regulatory-compliance initiatives are assigned to the subscription in report-only mode (CIS Azure v2.0.0, NIST CSF 2.0, ISO/IEC 27001:2022, 27002:2022, 27017:2015, NIST SP 800-53 Rev. 5, 800-171 Rev. 3, SOC 2 Type 2, PCI DSS v4.0.1, HITRUST/HIPAA): Azure Policy evaluates every resource against them continuously, at no cost. The Microsoft Cloud Security Benchmark is assessed by Defender for Cloud (free tier). Every merge re-plans the affected Terraform roots (showing any drift in what it touches) and regenerates this compliance evidence.'
            Evidence       = @('repo:terraform/shared/subscription/main.tf', 'policy:pa-iaclab-audit-* (10 assignments)', 'repo:azure-pipelines.yml', 'doc:GEN-EVIDENCE')
            Gaps           = @(
                @{ Id = 'GAP-CA-POLICY-RESULTS'; Description = 'Policy compliance results are visible in Azure but not yet copied into the published evidence.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'CIS-AZURE', 'NIST-CSF', 'NIST-800-53', 'NIST-800-171', 'SOC2', 'PCI-DSS', 'HIPAA'); Remediation = 'Phase C3: the publishing stage exports each assignment''s compliance summary into the evidence site on every merge.' }
                @{ Id = 'GAP-CA-DRIFT'; Description = 'No scheduled drift detection across all roots.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'NIST-800-53'); Remediation = 'Phase C4: nightly read-only plan of every root, alerting on any difference.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.5.36', 'A.8.16'); 'NIST-CSF' = @('DE.CM-09', 'ID.IM-01'); 'NIST-800-171' = @('03.12.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
