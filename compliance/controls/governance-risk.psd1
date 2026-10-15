# Planning (PL), program management (PM), risk assessment (RA),
# assessment (CA-2), acquisition/supply chain (SA-9, SR), privacy (PT)
# and information management (SI-12).
@{
    Controls = @(
        @{
            Id             = 'PL-2'
            Title          = 'System security and privacy plans'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The system security plan is generated from this control catalog on every merge, so it always describes the deployed system; the system description document covers boundary, architecture and data flows.'
            Evidence       = @('doc:GEN-SSP', 'doc:SYS-DESCRIPTION')
            Gaps           = @(
                @{ Id = 'GAP-PL-COVERAGE'; Description = 'The catalog covers the controls touched by what is built so far, not yet every control in the NIST SP 800-53 Moderate baseline.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('NIST-800-53', 'NIST-800-171'); Remediation = 'Phase C1b/C1c: load every framework''s full control list and crosswalks; every control gets a status.' }
                @{ Id = 'GAP-PL-ISO27017-2026'; Description = 'The ISO/IEC 27017 catalog follows the superseded 2015 edition (free as ITU-T X.1631 07/2015). The 2026 edition (aligned to ISO/IEC 27002:2022) and its twin ITU-T X.1631 (12/2025) are sold only; considered 2026-09-30.'; Blocker = 'Budget'; Cost = 'CHF 196 for one copy (IEC webstore, 2026-09-30), roughly USD 240'; RequiredBy = @('ISO27017'); Remediation = 'Would buy the 2026 edition, re-catalogue its controls with our own short names, and crosswalk through ISO/IEC 27001:2022 (NIST OLIR 155), since the new edition uses 27002:2022 numbering. Until then the 2015 catalog stays, labelled superseded on every page, and Azure Policy still measures the 2015 edition.' }
            )
        }
        @{
            Id             = 'PL-4'
            Title          = 'Rules of behavior'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Acceptable use policy drafted as a wireframe.'
            Evidence       = @('doc:POL-AUP')
            Gaps           = @(
                @{ Id = 'GAP-PL-AUP'; Description = 'Acceptable use policy not yet written and acknowledged.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'PCI-DSS', 'NIST-800-53', 'NIST-800-171', 'SOC2'); Remediation = 'Phase C5: write the policy; the owner''s acknowledgement is recorded in the PR that approves it.' }
            )
        }
        @{
            Id             = 'PM-9'
            Title          = 'Risk management strategy'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The risk method (RISK-METHOD, approved 2026-10-15) sets 5-point likelihood and impact scales, a low risk appetite applied to residual scores (1-6 accepted, 7-14 only as a recorded exception with its gap, 15 or more must be treated) and the treatment options. The risk register is code (compliance/risks.psd1) for the business it serves - DW Security Services, LLC, an eDiscovery provider (fictional; ISMS-SCOPE) - and the completeness check enforces the appetite on every pull request: a residual score of 15 or more, an exception without a recorded gap, or a risk citing a closed gap fails the pipeline.'
            Evidence       = @('doc:RISK-METHOD', 'doc:RISK-REGISTER', 'repo:compliance/risks.psd1', 'repo:compliance/tools/Test-Compliance.ps1')
        }
        @{
            Id             = 'RA-2'
            Title          = 'Security categorization'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every taggable resource carries a data_classification tag from POL-DATA''s classes (owner, 2026-10-08): restricted for the prod and prod DR databases and Key Vaults (built to hold regulated data), confidential for log workspaces and the flow-log, state and evidence storage, internal for resource groups, networks and alerting and for all of dev and test (regulated data never goes there). The classes are set in Terraform per environment, and a custom audit-only Azure Policy (pa-iaclab-audit-data-classification) reports any resource whose tag is missing or invalid; its results are in GEN-POLICY.'
            Evidence       = @('doc:POL-DATA', 'repo:terraform/shared/subscription/data-classification.tf', 'repo:terraform/environments/prod/main.tf', 'policy:pa-iaclab-audit-data-classification', 'doc:GEN-POLICY')
        }
        @{
            Id             = 'RA-3'
            Title          = 'Risk assessment'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The risk register (RISK-REGISTER, assessed 2026-10-15) scores 24 risks to the business and the platform - from cross-matter exposure of client data and broken chain of custody to account takeover and regional outage - before and after their measures, each linked to the controls that carry them and the gaps that keep them open. Risks to client data are avoided until the platform that handles it exists (stage 07): no client data is loaded. Re-assessed yearly and in the same pull request as any significant change.'
            Evidence       = @('doc:RISK-REGISTER', 'repo:compliance/risks.psd1', 'doc:HIPAA-RISK-ANALYSIS', 'doc:GEN-POAM')
            Gaps           = @(
                @{ Id = 'GAP-RA-ASSESSMENT'; Description = 'The HIPAA security risk analysis (45 CFR 164.308(a)(1)(ii)(A)) - required of the company as a business associate for health-record matters - is not yet written; the general risk register exists (2026-10-15).'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('HIPAA'); Remediation = 'Phase C5c: HIPAA-RISK-ANALYSIS for electronic protected health information in matter data, built from the risk register.' }
            )
        }
        @{
            Id             = 'RA-5'
            Title          = 'Vulnerability monitoring and scanning'
            Status         = 'Partially implemented'
            Responsibility = 'Shared'
            Implementation = 'Platform services are patched by Microsoft; Defender for Cloud (free) raises configuration recommendations against the Microsoft Cloud Security Benchmark.'
            Evidence       = @('doc:PROC-VULN')
            Gaps           = @(
                @{ Id = 'GAP-RA-SQL-VA'; Description = 'No database vulnerability assessment.'; Blocker = 'Budget'; Cost = 'Defender for SQL, about $15/server/month (estimate to verify)'; RequiredBy = @('PCI-DSS', 'HIPAA', 'NIST-800-53'); Remediation = 'Would enable Defender for SQL vulnerability assessment on prod with a recurring scan and tracked findings.' }
                @{ Id = 'GAP-RA-ASV'; Description = 'No quarterly external vulnerability scan by an Approved Scanning Vendor.'; Blocker = 'Budget'; Cost = 'Roughly $100 to several hundred dollars per year (vendor pricing varies)'; RequiredBy = @('PCI-DSS'); Remediation = 'Would contract an ASV for quarterly scans of every internet-facing endpoint (today: the SQL public endpoints, removed by GAP-SC-SQL-PUBLIC).' }
                @{ Id = 'GAP-RA-PENTEST'; Description = 'No annual penetration test.'; Blocker = 'Budget'; Cost = 'Typically several thousand dollars per test'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Would commission an annual internal and external penetration test by a qualified tester, plus after significant changes.' }
            )
        }
        @{
            Id             = 'CA-2'
            Title          = 'Control assessments'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The completeness check verifies the catalog, the risk register and the appetite on every pull request; Azure Policy measures ten frameworks continuously. The internal audit programme (PROG-AUDIT, approved 2026-10-15) sets an annual audit of every framework in scope, its method (sampling the pipeline-generated evidence, not the operator''s own statements), independence limits and how findings become pull requests.'
            Evidence       = @('doc:PROG-AUDIT', 'repo:compliance/tools')
            Gaps           = @(
                @{ Id = 'GAP-CA-INTERNAL-AUDIT'; Description = 'Programme defined (2026-10-15); the first internal audit has not been performed yet, and with one operator it is a self-assessment against generated evidence, not an independent audit.'; Blocker = 'Planned'; Cost = '$0 (an independent reviewer for the annual audit: roughly $1,500-5,000, if one were engaged)'; RequiredBy = @('ISO27001', 'SOC2', 'NIST-800-53', 'NIST-800-171'); Remediation = 'First internal audit by 2026-12-31 per PROG-AUDIT, recorded as a PR with findings and corrective actions; an independent reviewer when the company has a second person or budget.' }
            )
        }
        @{
            Id             = 'SA-9'
            Title          = 'External system services'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'External services are few and listed: Microsoft Azure, Azure DevOps, Microsoft Entra ID (ETSU tenant), HashiCorp (Terraform and provider registry), the winget package source. Microsoft''s ISO 27001, SOC 2 and PCI attestations cover the platform.'
            Evidence       = @('doc:REG-SUPPLIERS', 'doc:STMT-SHARED-RESP')
            Gaps           = @(
                @{ Id = 'GAP-SA-SUPPLIER-REVIEW'; Description = 'Supplier attestations (Microsoft SOC 2, ISO certificates) not yet collected and reviewed annually.'; Blocker = 'Planned'; Cost = '$0 (Microsoft Service Trust Portal)'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'HIPAA', 'NIST-CSF'); Remediation = 'Phase C5: annual review recorded in the supplier register.' }
            )
        }
        @{
            Id             = 'SR-3'
            Title          = 'Supply chain controls and processes'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Terraform providers are pinned to exact versions with cryptographic checksums (.terraform.lock.hcl, committed); the Terraform binary version is enforced by the pipeline; upgrades happen only by PR after reading release notes.'
            Evidence       = @('repo:terraform/environments/prod/.terraform.lock.hcl', 'repo:azure-pipelines.yml', 'doc:REF-CICD')
        }
        @{
            Id             = 'PT-2'
            Title          = 'Authority to process personally identifiable information'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'The environment is designed as if it holds student records, health information and cardholder data; no real regulated data is loaded.'
            Evidence       = @('doc:POL-PRIVACY', 'doc:REG-PROCESSING')
            Gaps           = @(
                @{ Id = 'GAP-PT-PRIVACY'; Description = 'Privacy policy, processing register and data-subject procedures not yet written.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27701', 'ISO27018', 'HIPAA', 'FERPA'); Remediation = 'Phase C5.' }
                @{ Id = 'GAP-PT-ISO27018-TEXT'; Description = 'ISO/IEC 27018 has no free edition, so its extended PII-processor controls are not catalogued or mapped. The current edition is ISO/IEC 27018:2025 (edition 3, 2025-08-26, aligned to ISO/IEC 27002:2022); considered 2026-09-30.'; Blocker = 'Budget'; Cost = 'CHF 179 for one copy (IEC webstore, 2026-09-30), roughly USD 220'; RequiredBy = @('ISO27018'); Remediation = 'Would buy the 2025 edition, catalogue its cloud PII-processor controls (own short names) and map them to 800-53 by the author. Compensating: ISO/IEC 27701:2019 Annex B (PII processors, catalogued) covers most of the same obligations.' }
                @{ Id = 'GAP-PT-ISO27701-2025'; Description = 'The ISO/IEC 27701 catalog follows the superseded 2019 edition. ISO/IEC 27701:2025 (edition 2, 2025-10-14) is a standalone privacy management system with a restructured Annex A; it is sold only, and no free crosswalk to it exists yet; considered 2026-09-30.'; Blocker = 'Budget'; Cost = 'CHF 225 for one copy (IEC webstore, 2026-09-30), roughly USD 280'; RequiredBy = @('ISO27701'); Remediation = 'Would buy the 2025 edition, re-catalogue its clauses and Annex A controls with our own short names, and map them to 800-53 by the author (or through NIST Privacy Framework 1.1 once NIST finalises it and a crosswalk is published). Until then the 2019 catalog stays, labelled superseded on every page.' }
            )
        }
        @{
            Id             = 'SI-12'
            Title          = 'Information management and retention'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Retention periods are set per resource in Terraform (logs, backups, soft delete) but not yet driven by a written standard.'
            Evidence       = @('doc:STD-RETENTION')
            Gaps           = @(
                @{ Id = 'GAP-SI-RETENTION-STD'; Description = 'No retention and disposal standard tying each data type to legal requirements (HIPAA 6 years for documentation, PCI 12 months for logs, FERPA disclosure records for the life of the record).'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('HIPAA', 'PCI-DSS', 'FERPA', 'ISO27001', 'NIST-800-171'); Remediation = 'Phase C5, then align Terraform retention settings to it.' }
            )
        }
    )
}
