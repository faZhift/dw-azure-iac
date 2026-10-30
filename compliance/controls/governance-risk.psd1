# Planning (PL), program management (PM), risk assessment (RA),
# assessment (CA-2), acquisition/supply chain (SA-9, SR), privacy (PT)
# and information management (SI-12, MP-6).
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
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The acceptable use policy (POL-AUP, approved 2026-10-15) sets permitted use of client data (its own matter only), prohibited actions (changes outside break-glass, real client data in the lab, downloads outside authorized exports, unapproved tools including AI assistants, shared credentials, undeclared conflicts), device requirements, prompt incident reporting, monitoring and consequences. The owner acknowledged it on 2026-10-15 (recorded in POL-AUP and POL-HR; re-acknowledged every year, next by 2027-10-15); reviewers acknowledge it before access, recorded per person in the stage 07 user register.'
            Evidence       = @('doc:POL-AUP', 'doc:POL-HR')
        }
        @{
            Id             = 'PL-8'
            Title          = 'Security and privacy architectures'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The security architecture is defence in depth: identity-only access with no storage keys, private network paths behind deny-by-default network security groups, Azure Policy deny guardrails, encryption in transit and at rest, a diagnostic setting on every resource, and tier-0 identities and state kept apart from the pipeline (SYS-DESCRIPTION, STD-CRYPTO); the reasoning behind each major choice is kept as architecture decision records (docs/adr). The client data flow (SYS-DATA-FLOW) is as built since 2026-10-26: a boundary around each matter (its own container and customer-managed key), the ethical wall enforced on the server and tested against every persona and every matter on every build (PR 159); intake and the processing sandbox are designed, not built. The architecture overview (docs/architecture.md, on the showcase) draws the platform and links each choice to its decision record.'
            Evidence       = @('doc:SYS-DATA-FLOW', 'doc:SYS-DESCRIPTION', 'doc:STD-CRYPTO', 'repo:docs/adr/README.md', 'repo:docs/architecture.md', 'pr:159', 'repo:app/review/test/wall.test.ts')
            Gaps           = @(
                @{ Id = 'GAP-PL-MATTER-ISOLATION'; Description = 'Separation between matters is enforced and tested in the application (the ethical wall, every build) and by a key per matter, but not by identity at the storage layer: the review app''s one identity may read every matter container (role-iaclab-review-app, matter-* containers), so a compromised app could read every matter. Replaces GAP-PL-DATAFLOW-ASBUILT (closed 2026-10-26: the data flow is as built and app-layer separation is tested).'; Blocker = 'Planned'; Cost = '$0 in Azure; a tier-0 identity and grant per matter, and app work'; RequiredBy = @('PCI-DSS', 'SOC2', 'NIST-800-53'); Remediation = 'Before any cardholder (or other client) matter is loaded: one user-assigned identity per matter, granted only that matter''s container and key in tier 0, the app choosing the identity by matter; then a segmentation test proving one matter''s identity is refused every other matter''s container (the PCI DSS segmentation test in PCI-SCOPE). Until then no client data is loaded (R-01 is Avoid).' }
            )
        }
        @{
            Id             = 'PM-2'
            Title          = 'Information security program leadership role'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The system owner is appointed chief information security officer (CISO) and HIPAA security official (ORG-ROLES, 2026-10-15). The CISO reports to the managing member, not to the chief technology officer, so the function that checks the platform is independent of the one that builds it. In this lab one person holds every role (REG-RISK-ACCEPT, separation of duties).'
            Evidence       = @('doc:ORG-ROLES', 'doc:POL-ISP')
        }
        @{
            Id             = 'PM-11'
            Title          = 'Mission and business process definition'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The companys services (ISMS-SCOPE), departments (ORG-ROLES) and business processes, with their impact over time and recovery needs (REC-BIA), are defined and approved (2026-10-15); protection needs follow from data classification (POL-DATA) and the client data flow (SYS-DATA-FLOW). Reviewed every year and when the services change. The company is simulated (STMT-REAL-SIMULATED); the definitions drive the real platforms targets.'
            Evidence       = @('doc:ISMS-SCOPE', 'doc:ORG-ROLES', 'doc:REC-BIA', 'doc:POL-DATA')
        }
        @{
            Id             = 'PM-29'
            Title          = 'Risk management program leadership roles'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The CISO leads the risk management program (RISK-METHOD, RISK-REGISTER); the managing member is the risk executive who accepts any risk in the exception band (ORG-ROLES, responsibility matrix). The roles are confirmed every year in the management review.'
            Evidence       = @('doc:ORG-ROLES', 'doc:RISK-METHOD', 'doc:REC-MGMT-REVIEW')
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
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The risk register (RISK-REGISTER, assessed 2026-10-15) scores 29 risks to the business and the platform - from cross-matter exposure and broken chain of custody to ransomware and account takeover - before and after their measures, each linked to its controls and gaps, with the low appetite enforced by the pipeline. The HIPAA security risk analysis (HIPAA-RISK-ANALYSIS, 2026-10-15) applies it to every place health data would be held. Re-assessed yearly and in the same pull request as any significant change.'
            Evidence       = @('doc:RISK-REGISTER', 'repo:compliance/risks.psd1', 'doc:HIPAA-RISK-ANALYSIS', 'doc:GEN-POAM')
        }
        @{
            Id             = 'RA-9'
            Title          = 'Criticality analysis'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The business impact analysis (REC-BIA, 2026-10-15) tiers every business process by maximum tolerable downtime and by integrity needs, names the critical assets behind each Tier 1 process, and ranks suppliers by criticality (Microsoft and ETSU critical). Its findings set the recovery targets, the recovery order and stage 07s design.'
            Evidence       = @('doc:REC-BIA', 'doc:REG-SUPPLIERS')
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
            Implementation = 'External services are few and listed with what each can reach (REG-SUPPLIERS): Microsoft (Azure, Entra ID, Azure DevOps - hosts everything), ETSU (identity tenant), HashiCorp and package sources (code only, pinned and checksummed). Microsoft''s ISO 27001, SOC 2, PCI DSS and HIPAA offerings cover the platform; the annual review procedure and its first record are in REG-SUPPLIERS (2026-10-15). Reports read 2026-10-16: Azure DevOps'' SOC 2 Type 2 (2024-10-01 to 2025-09-30, unqualified, no exceptions; its one complementary user entity control is met by the quarterly access review) and Azure''s SOC 2 Type 2 (2025-04-01 to 2026-03-31, unqualified, seven sampled exceptions inside Microsoft, none changing a risk rating here; its applicable complementary user entity responsibilities mapped, one not yet met) and the Azure bridge letter for 2026-07-01 to 2026-09-30. The HIPAA business associate agreement was determined not available for the Azure for Students offer, so no health data may be loaded here (REG-BAA).'
            Evidence       = @('doc:REG-SUPPLIERS', 'doc:STMT-SHARED-RESP', 'doc:REG-BAA')
            Gaps           = @(
                @{ Id = 'GAP-SA-SUPPLIER-REVIEW'; Description = 'Partially remediated 2026-10-16: Azure''s SOC 2 Type 2 report (to 2026-03-31), Azure DevOps'' SOC 2 Type 2 report and the Azure bridge letter are read and recorded, and the business associate agreement question is answered (not available for this offer). Azure''s complementary user entity responsibility to lock workstations after inactivity is met (AC-11, 2026-10-17). Remaining: (1) evidence for Azure from 2026-04-01 to 2026-06-30 - the bridge letter extends a report ending 2026-06-30 that Microsoft has not yet published (owner checked the Service Trust Portal 2026-10-16); (2) Azure DevOps'' report for the year to 2026-09-30 once published.'; Blocker = 'Planned'; Cost = '$0 (Microsoft Service Trust Portal)'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'HIPAA', 'NIST-CSF'); Remediation = 'Owner downloads the Azure report ending 2026-06-30 once Microsoft publishes it and Azure DevOps'' next report from the Service Trust Portal (Audit Reports, SOC); each review (period, opinion, exceptions, complementary controls) is recorded in REG-SUPPLIERS by PR.' }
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
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The company processes personal data only as its clients'' processor, business associate or school official, on their documented instructions (POL-PRIVACY, approved 2026-10-15): purpose limited to the client''s matter, minimized, never sold; rights requests forwarded to the client; every disclosure logged; FERPA handling per FERPA-HANDLING; every processing activity in REG-PROCESSING. No client data is loaded yet.'
            Evidence       = @('doc:POL-PRIVACY', 'doc:REG-PROCESSING', 'doc:FERPA-HANDLING', 'doc:REG-BAA')
            Gaps           = @(
                @{ Id = 'GAP-PT-ISO27018-TEXT'; Description = 'ISO/IEC 27018 has no free edition, so its extended PII-processor controls are not catalogued or mapped. The current edition is ISO/IEC 27018:2025 (edition 3, 2025-08-26, aligned to ISO/IEC 27002:2022); considered 2026-09-30.'; Blocker = 'Budget'; Cost = 'CHF 179 for one copy (IEC webstore, 2026-09-30), roughly USD 220'; RequiredBy = @('ISO27018'); Remediation = 'Would buy the 2025 edition, catalogue its cloud PII-processor controls (own short names) and map them to 800-53 by the author. Compensating: ISO/IEC 27701:2019 Annex B (PII processors, catalogued) covers most of the same obligations.' }
                @{ Id = 'GAP-PT-ISO27701-2025'; Description = 'The ISO/IEC 27701 catalog follows the superseded 2019 edition. ISO/IEC 27701:2025 (edition 2, 2025-10-14) is a standalone privacy management system with a restructured Annex A; it is sold only, and no free crosswalk to it exists yet; considered 2026-09-30.'; Blocker = 'Budget'; Cost = 'CHF 225 for one copy (IEC webstore, 2026-09-30), roughly USD 280'; RequiredBy = @('ISO27701'); Remediation = 'Would buy the 2025 edition, re-catalogue its clauses and Annex A controls with our own short names, and map them to 800-53 by the author (or through NIST Privacy Framework 1.1 once NIST finalises it and a crosswalk is published). Until then the 2019 catalog stays, labelled superseded on every page.' }
            )
        }
        @{
            Id             = 'SI-12'
            Title          = 'Information management and retention'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The retention and disposal standard (STD-RETENTION, approved 2026-10-15) ties each data type to its requirement: client matter data by matter, with legal holds that nobody can override (Azure Blob legal holds, stage 07) and disposition by reviewed PR with a destruction certificate; logs and evidence 365 days (PCI DSS 10.5.1); security documentation in never-rewritten git history (HIPAA 6 years); FERPA disclosure logs for the life of the records. Live settings in Terraform match it.'
            Evidence       = @('doc:STD-RETENTION', 'repo:terraform/modules/monitoring/main.tf', 'repo:terraform/modules/database/main.tf', 'repo:terraform/modules/evidence/main.tf')
        }
        @{
            Id             = 'MP-6'
            Title          = 'Media sanitization'
            Status         = 'Implemented'
            Responsibility = 'Shared'
            Implementation = 'A closed matter is destroyed by a reviewed PR (STD-RETENTION, design of stage 07 section 6.4): its container deleted, its encryption scope disabled and its own customer-managed key deleted (crypto-shredding), so no copy - soft-deleted, geo-redundant secondary or backup - can be read again; the account''s delete lock is lifted only behind the owner''s manual verification. The "Closed matters are gone" job checked every disposed matter nightly until 2026-10-29 (GAP-CA-NIGHTLY); a two-part destruction certificate (REG-DISPOSITION) records each one with the SHA-256 of its deletion log records (scripts/Export-DeletionRecords.ps1). Proven end to end on the dev canary dw-2026-9001 (PR 154, deploy #20261018.16; certificate DW-CERT-0001 part 1, 2026-10-26). Physical media in Microsoft''s datacenters are sanitized by Microsoft (inherited).'
            Evidence       = @('doc:REG-DISPOSITION', 'pr:154', 'build:375', 'repo:scripts/Sync-MatterDocuments.ps1', 'repo:scripts/Export-DeletionRecords.ps1', 'repo:compliance/evidence/2026-10-26-dw-2026-9001-deletion-records.json', 'repo:terraform/modules/matter-storage/main.tf')
        }
    )
}
