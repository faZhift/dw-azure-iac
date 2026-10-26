# Every compliance framework this environment is built to align with.
# Read by compliance/tools (the completeness check and the site
# generator). Changed only through pull requests.
#
# Id           - short key used everywhere else (control mappings, documents)
# Policy       - the Azure Policy built-in initiative that measures it, if
#                any (assigned audit-only in phase C2), else $null
# License      - how its text may be used here. Licensed standards (ISO,
#                PCI, CIS, AICPA) are referenced by control ID in our own
#                words; public-domain ones (NIST, HHS, ED) may be quoted.
# Documents    - document Ids (compliance/documents.psd1) an auditor for
#                this framework is handed, in the order they'd read them
@{
    Frameworks = @(
        @{
            Id        = 'ISO27001'
            Name      = 'ISO/IEC 27001:2022 (with ISO/IEC 27002:2022 guidance)'
            Kind      = 'Certification'
            Publisher = 'ISO/IEC'
            Source    = 'https://www.iso.org/standard/27001'
            License   = 'Licensed text: control IDs only, own wording'
            Policy    = 'ISO/IEC 27001 2022'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'ISMS-SCOPE', 'POL-ISP', 'ORG-ROLES', 'RISK-METHOD', 'RISK-REGISTER', 'GEN-SOA', 'GEN-INVENTORY', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'POL-ACCESS', 'PROC-CHANGE', 'REG-CHANGES-MANUAL', 'REG-CHANGES-PIR', 'PLAN-CONFIG', 'STD-LOGGING', 'PROC-VULN', 'PLAN-IR', 'PLAN-BCDR', 'REC-BIA', 'STD-CRYPTO', 'POL-DATA', 'STD-SECDEV', 'REG-SUPPLIERS', 'POL-HR', 'POL-AUP', 'STMT-PHYSICAL', 'PROG-AUDIT', 'REC-MGMT-REVIEW', 'REG-RISK-ACCEPT', 'GEN-POAM', 'GEN-CHANGELOG', 'GEN-EVIDENCE', 'REG-DISPOSITION')
        }
        @{
            Id        = 'ISO27017'
            Name      = 'ISO/IEC 27017:2015 (cloud services controls)'
            Kind      = 'Certification extension'
            Publisher = 'ISO/IEC'
            Source    = 'https://www.iso.org/standard/43757.html'
            License   = 'Licensed text: control IDs only, own wording'
            Policy    = 'ISO/IEC 27017 2015'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-27017-MATRIX', 'ISMS-SCOPE', 'ORG-ROLES', 'STMT-SHARED-RESP', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-SOA', 'REG-SUPPLIERS', 'PROC-CHANGE', 'REG-CHANGES-MANUAL', 'REG-CHANGES-PIR', 'STD-LOGGING', 'GEN-EVIDENCE', 'REC-BIA')
        }
        @{
            Id        = 'ISO27018'
            Name      = 'ISO/IEC 27018:2025 (PII in public clouds)'
            Kind      = 'Certification extension'
            Publisher = 'ISO/IEC'
            Source    = 'https://www.iso.org/standard/27018'
            License   = 'Licensed text: control IDs only, own wording'
            Policy    = $null
            Documents = @('STMT-REAL-SIMULATED', 'ISMS-SCOPE', 'POL-DATA', 'SYS-DATA-FLOW', 'POL-PRIVACY', 'REG-SUPPLIERS', 'PLAN-IR', 'STD-RETENTION', 'REG-DISPOSITION', 'GEN-SOA', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'ISO27701'
            Name      = 'ISO/IEC 27701:2019 (privacy information management)'
            Kind      = 'Certification extension'
            Publisher = 'ISO/IEC'
            Source    = 'https://www.iso.org/standard/71670.html'
            License   = 'Licensed text: control IDs only, own wording'
            Policy    = $null
            Documents = @('STMT-REAL-SIMULATED', 'GEN-27701-MATRIX', 'ISMS-SCOPE', 'POL-PRIVACY', 'POL-DATA', 'SYS-DATA-FLOW', 'REG-PROCESSING', 'STD-RETENTION', 'REG-DISPOSITION', 'PLAN-IR', 'REG-SUPPLIERS', 'GEN-SOA', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'CIS-AZURE'
            Name      = 'CIS Microsoft Azure Benchmarks (Foundations v6.0.0 + Database and Storage Services v2.0.0, sections in use)'
            Kind      = 'Technical benchmark'
            Publisher = 'Center for Internet Security'
            Source    = 'https://www.cisecurity.org/benchmark/azure'
            License   = 'CC BY-NC-SA 4.0 (non-commercial use): recommendation titles attributed to the Center for Internet Security'
            Policy    = 'CIS Microsoft Azure Foundations Benchmark v2.0.0'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-CIS', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-INVENTORY', 'PLAN-CONFIG', 'STD-LOGGING', 'REG-RISK-ACCEPT', 'GEN-POAM', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'NIST-CSF'
            Name      = 'NIST Cybersecurity Framework (CSF) 2.0'
            Kind      = 'Framework (self-assessed profile)'
            Publisher = 'NIST'
            Source    = 'https://www.nist.gov/cyberframework'
            License   = 'Public domain'
            Policy    = 'NIST CSF v2.0'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-CSF-PROFILE', 'POL-ISP', 'ORG-ROLES', 'RISK-METHOD', 'RISK-REGISTER', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-INVENTORY', 'PLAN-IR', 'PLAN-BCDR', 'REC-BIA', 'REG-SUPPLIERS', 'GEN-POAM', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'NIST-800-53'
            Name      = 'NIST SP 800-53 Rev. 5 (Moderate baseline)'
            Kind      = 'Control catalog (authorization / SSP)'
            Publisher = 'NIST'
            Source    = 'https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final'
            License   = 'Public domain'
            Policy    = 'NIST SP 800-53 Rev. 5'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-SSP', 'ORG-ROLES', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-INVENTORY', 'RISK-METHOD', 'RISK-REGISTER', 'PLAN-CONFIG', 'PLAN-IR', 'PLAN-BCDR', 'REC-BIA', 'GEN-POAM', 'GEN-EVIDENCE', 'REG-DISPOSITION')
        }
        @{
            Id        = 'NIST-800-171'
            Name      = 'NIST SP 800-171 Rev. 3 (Controlled Unclassified Information)'
            Kind      = 'Requirements (SSP + POA&M)'
            Publisher = 'NIST'
            Source    = 'https://csrc.nist.gov/pubs/sp/800/171/r3/final'
            License   = 'Public domain'
            Policy    = 'NIST 800-171 R3'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-800-171-MATRIX', 'GEN-SSP', 'ORG-ROLES', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-INVENTORY', 'POL-DATA', 'PLAN-IR', 'GEN-POAM', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'SOC2'
            Name      = 'SOC 2 (AICPA Trust Services Criteria 2017, revised points of focus 2022)'
            Kind      = 'Attestation (Type II)'
            Publisher = 'AICPA'
            Source    = 'https://www.aicpa-cima.com/resources/landing/system-and-organization-controls-soc-suite-of-services'
            License   = 'Licensed text: criteria IDs only, own wording'
            Policy    = 'SOC 2 Type 2'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'SOC2-SYSTEM-DESCRIPTION', 'GEN-SOC2-MATRIX', 'POL-ISP', 'ORG-ROLES', 'RISK-REGISTER', 'PROC-CHANGE', 'REG-CHANGES-MANUAL', 'REG-CHANGES-PIR', 'POL-ACCESS', 'STD-LOGGING', 'PLAN-IR', 'PLAN-BCDR', 'REC-BIA', 'REG-SUPPLIERS', 'REG-RISK-ACCEPT', 'GEN-CHANGELOG', 'GEN-EVIDENCE', 'SYS-DATA-FLOW', 'REG-DISPOSITION')
        }
        @{
            Id        = 'PCI-DSS'
            Name      = 'PCI DSS v4.0.1'
            Kind      = 'Assessment (Report on Compliance)'
            Publisher = 'PCI Security Standards Council'
            Source    = 'https://www.pcisecuritystandards.org/document_library/'
            License   = 'Licensed text: requirement IDs only, own wording'
            Policy    = 'PCI DSS v4.0.1'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'PCI-SCOPE', 'GEN-PCI-MATRIX', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'POL-ISP', 'ORG-ROLES', 'POL-ACCESS', 'STD-CRYPTO', 'STD-LOGGING', 'PROC-VULN', 'PLAN-IR', 'REC-BIA', 'STD-SECDEV', 'PROC-CHANGE', 'REG-CHANGES-MANUAL', 'REG-CHANGES-PIR', 'REG-SUPPLIERS', 'GEN-POAM', 'GEN-EVIDENCE', 'REG-DISPOSITION')
        }
        @{
            Id        = 'HIPAA'
            Name      = 'HIPAA Security Rule (45 CFR Part 164, Subpart C), with Breach Notification (Subpart D)'
            Kind      = 'Regulation (risk analysis + safeguards)'
            Publisher = 'US HHS'
            Source    = 'https://www.hhs.gov/hipaa/for-professionals/security/index.html'
            License   = 'Public domain'
            Policy    = 'HITRUST/HIPAA'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'HIPAA-RISK-ANALYSIS', 'GEN-HIPAA-MATRIX', 'REG-BAA', 'POL-ISP', 'ORG-ROLES', 'POL-ACCESS', 'STD-LOGGING', 'PLAN-IR', 'PLAN-BCDR', 'REC-BIA', 'STD-CRYPTO', 'POL-HR', 'GEN-POAM', 'GEN-EVIDENCE', 'SYS-DATA-FLOW', 'REG-DISPOSITION')
        }
        @{
            Id        = 'FERPA'
            Name      = 'FERPA (20 U.S.C. 1232g; 34 CFR Part 99)'
            Kind      = 'Regulation (education records)'
            Publisher = 'US Department of Education'
            Source    = 'https://studentprivacy.ed.gov/'
            License   = 'Public domain'
            Policy    = $null
            Documents = @('STMT-REAL-SIMULATED', 'GEN-FERPA-MATRIX', 'FERPA-HANDLING', 'POL-DATA', 'SYS-DATA-FLOW', 'POL-ACCESS', 'STD-LOGGING', 'PLAN-IR', 'STD-RETENTION', 'REG-DISPOSITION', 'GEN-EVIDENCE')
        }
        @{
            Id        = 'MCSB'
            Name      = 'Microsoft Cloud Security Benchmark v2'
            Kind      = 'Technical benchmark (Azure-native)'
            Publisher = 'Microsoft'
            Source    = 'https://learn.microsoft.com/security/benchmark/azure/'
            License   = 'Microsoft documentation'
            Policy    = 'Microsoft cloud security benchmark v2'
            Documents = @('STMT-REAL-SIMULATED', 'GEN-POLICY', 'GEN-MCSB-MATRIX', 'SYS-DESCRIPTION', 'SYS-DATA-FLOW', 'GEN-INVENTORY', 'STD-LOGGING', 'GEN-POAM', 'GEN-EVIDENCE')
        }
    )
}
