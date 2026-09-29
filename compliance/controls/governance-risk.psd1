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
            )
            Mappings       = @{ 'ISO27001' = @('A.5.1', 'A.5.37'); 'NIST-CSF' = @('GV.PO-01'); 'NIST-800-171' = @('03.15.02') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.5.10'); 'NIST-CSF' = @('GV.PO-01'); 'NIST-800-171' = @('03.15.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'PM-9'
            Title          = 'Risk management strategy'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Risk methodology and register exist as wireframes.'
            Evidence       = @('doc:RISK-METHOD', 'doc:RISK-REGISTER')
            Gaps           = @(
                @{ Id = 'GAP-PM-RISK'; Description = 'Risk methodology and appetite not yet defined.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'NIST-CSF', 'SOC2', 'HIPAA', 'PCI-DSS'); Remediation = 'Phase C5.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.5.1'); 'NIST-CSF' = @('GV.RM-01', 'GV.RM-02') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'RA-3'
            Title          = 'Risk assessment'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Gaps in this catalog feed the plan of action; a formal risk assessment (and the HIPAA security risk analysis) is a wireframe.'
            Evidence       = @('doc:RISK-REGISTER', 'doc:HIPAA-RISK-ANALYSIS', 'doc:GEN-POAM')
            Gaps           = @(
                @{ Id = 'GAP-RA-ASSESSMENT'; Description = 'No formal risk assessment or HIPAA security risk analysis yet.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'HIPAA', 'PCI-DSS', 'SOC2', 'NIST-800-53', 'NIST-800-171', 'NIST-CSF'); Remediation = 'Phase C5: assess threats, likelihood and impact per asset; HIPAA risk analysis per 164.308(a)(1)(ii)(A).' }
            )
            Mappings       = @{ 'ISO27001' = @('A.5.7'); 'NIST-CSF' = @('ID.RA-03', 'ID.RA-04', 'ID.RA-05'); 'NIST-800-171' = @('03.11.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.8.8'); 'NIST-CSF' = @('ID.RA-01'); 'NIST-800-171' = @('03.11.02') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'CA-2'
            Title          = 'Control assessments'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'The completeness check verifies the catalog on every PR; an internal audit programme is a wireframe.'
            Evidence       = @('doc:PROG-AUDIT', 'repo:compliance/tools')
            Gaps           = @(
                @{ Id = 'GAP-CA-INTERNAL-AUDIT'; Description = 'No internal audit performed yet.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'SOC2', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Phase C5: annual internal audit against every framework, recorded as a PR with findings and corrective actions.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.5.35', 'A.5.36'); 'NIST-CSF' = @('ID.IM-01'); 'NIST-800-171' = @('03.12.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.5.19', 'A.5.22', 'A.5.23'); 'NIST-CSF' = @('GV.SC-04', 'GV.SC-07', 'ID.AM-04'); 'NIST-800-171' = @('03.16.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'SR-3'
            Title          = 'Supply chain controls and processes'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Terraform providers are pinned to exact versions with cryptographic checksums (.terraform.lock.hcl, committed); the Terraform binary version is enforced by the pipeline; upgrades happen only by PR after reading release notes.'
            Evidence       = @('repo:terraform/environments/prod/.terraform.lock.hcl', 'repo:azure-pipelines.yml', 'doc:REF-CICD')
            Mappings       = @{ 'ISO27001' = @('A.5.21'); 'NIST-CSF' = @('GV.SC-05', 'ID.RA-09'); 'NIST-800-171' = @('03.17.03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            )
            Mappings       = @{ 'ISO27001' = @('A.5.34'); 'NIST-CSF' = @('GV.OC-03') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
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
            Mappings       = @{ 'ISO27001' = @('A.5.33', 'A.8.10'); 'NIST-CSF' = @('PR.DS-01'); 'NIST-800-171' = @('03.14.08') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
