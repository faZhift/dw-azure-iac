# Every document in the audit set. Read by compliance/tools. Changed
# only through pull requests - a document's content changes in the same
# PR as the infrastructure it describes.
#
# Type      - Policy | Standard | Procedure | Plan | Register | Record |
#             Statement | Description | Generated | Reference
# Source    - Authored:  compliance/documents/<Source>  (Markdown)
#             Generated: the generator section that builds it
#             Reference: an existing repo file linked as evidence
# Owner     - the accountable role (this environment has one person in
#             every role; see REG-RISK-ACCEPT, separation of duties)
# Review    - how often it must be re-approved (Annual) or whether it's
#             rebuilt on every change (Every merge)
@{
    Documents = @(
        # ---- Read first ----------------------------------------------------
        @{ Id = 'STMT-REAL-SIMULATED'; Type = 'Statement'; Title = 'What is real and what is simulated';             Source = 'statement-real-and-simulated.md'; Owner = 'System owner'; Review = 'Annual' }

        # ---- ISMS core -----------------------------------------------------
        @{ Id = 'ISMS-SCOPE';        Type = 'Statement';   Title = 'ISMS scope, context and interested parties';     Source = 'isms-scope.md';               Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'POL-ISP';           Type = 'Policy';      Title = 'Information security policy';                    Source = 'policy-information-security.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'RISK-METHOD';       Type = 'Procedure';   Title = 'Risk assessment and treatment methodology';      Source = 'risk-methodology.md';         Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'RISK-REGISTER';     Type = 'Register';    Title = 'Risk register and treatment plan';               Source = 'risk-register.md';            Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-RISK-ACCEPT';   Type = 'Register';    Title = 'Accepted risks and exceptions';                  Source = 'risk-acceptances.md';         Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PROG-AUDIT';        Type = 'Plan';        Title = 'Internal audit programme';                       Source = 'internal-audit.md';           Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REC-MGMT-REVIEW';   Type = 'Record';      Title = 'Management review records';                      Source = 'management-review.md';        Owner = 'System owner'; Review = 'Annual' }

        # ---- Policies and standards ---------------------------------------
        @{ Id = 'POL-ACCESS';        Type = 'Policy';      Title = 'Access control and identity policy';             Source = 'policy-access-control.md';    Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'POL-DATA';          Type = 'Policy';      Title = 'Data classification and handling policy';        Source = 'policy-data-classification.md'; Owner = 'Data owner'; Review = 'Annual' }
        @{ Id = 'POL-PRIVACY';       Type = 'Policy';      Title = 'Privacy policy (PII, PHI, education records)';   Source = 'policy-privacy.md';           Owner = 'Data owner';   Review = 'Annual' }
        @{ Id = 'POL-HR';            Type = 'Policy';      Title = 'Personnel security and awareness training';      Source = 'policy-personnel.md';         Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'POL-AUP';           Type = 'Policy';      Title = 'Acceptable use policy';                          Source = 'policy-acceptable-use.md';    Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'STD-CRYPTO';        Type = 'Standard';    Title = 'Cryptography and key management standard';       Source = 'standard-cryptography.md';    Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'STD-LOGGING';       Type = 'Standard';    Title = 'Logging and monitoring standard';                Source = 'standard-logging.md';         Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'STD-SECDEV';        Type = 'Standard';    Title = 'Secure development standard (infrastructure as code)'; Source = 'standard-secure-development.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'STD-RETENTION';     Type = 'Standard';    Title = 'Data retention and disposal standard';           Source = 'standard-retention.md';       Owner = 'Data owner';   Review = 'Annual' }

        # ---- Procedures and plans -----------------------------------------
        @{ Id = 'PROC-CHANGE';       Type = 'Procedure';   Title = 'Change management procedure';                    Source = 'procedure-change-management.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-CHANGES-MANUAL'; Type = 'Register';   Title = 'Manual change register (changes the pipeline can''t make)'; Source = 'changes-manual.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-DISPOSITION';   Type = 'Register';    Title = 'Destruction certificates';                       Source = 'disposition-certificates.md'; Owner = 'Data owner';   Review = 'Annual' }
        @{ Id = 'REG-CHANGES-PIR';   Type = 'Register';    Title = 'Post-implementation reviews (failed and emergency changes)'; Source = 'changes-post-implementation-reviews.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PLAN-CONFIG';       Type = 'Plan';        Title = 'Configuration management plan';                  Source = 'plan-configuration-management.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PROC-VULN';         Type = 'Procedure';   Title = 'Vulnerability and patch management procedure';   Source = 'procedure-vulnerability.md';  Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PLAN-IR';           Type = 'Plan';        Title = 'Incident response and breach notification plan'; Source = 'plan-incident-response.md';   Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REC-BIA';           Type = 'Record';      Title = 'Business impact analysis';                       Source = 'business-impact-analysis.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PLAN-BCDR';         Type = 'Plan';        Title = 'Business continuity and disaster recovery plan'; Source = 'plan-bcdr.md';                Owner = 'System owner'; Review = 'Annual' }

        # ---- Descriptions and statements ----------------------------------
        @{ Id = 'ORG-ROLES';         Type = 'Description'; Title = 'Organization, roles and separation of duties';   Source = 'organization-roles.md';       Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'SYS-DATA-FLOW';     Type = 'Description'; Title = 'Client data flow and trust boundaries';          Source = 'data-flow.md';                Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'SYS-DESCRIPTION';   Type = 'Description'; Title = 'System description, boundary and architecture';  Source = 'system-description.md';       Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'STMT-SHARED-RESP';  Type = 'Statement';   Title = 'Cloud shared-responsibility statement';          Source = 'shared-responsibility.md';    Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'STMT-PHYSICAL';     Type = 'Statement';   Title = 'Physical and environmental security (inherited)'; Source = 'physical-security.md';       Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-SUPPLIERS';     Type = 'Register';    Title = 'Supplier and third-party register';              Source = 'supplier-register.md';        Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-BAA';           Type = 'Register';    Title = 'Business associate agreements (HIPAA)';          Source = 'hipaa-baa-register.md';       Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'REG-PROCESSING';    Type = 'Register';    Title = 'Record of processing activities (PII)';          Source = 'processing-register.md';      Owner = 'Data owner';   Review = 'Annual' }

        # ---- Framework-specific --------------------------------------------
        @{ Id = 'SOC2-SYSTEM-DESCRIPTION'; Type = 'Description'; Title = 'SOC 2 system description (DC 200 structure)'; Source = 'soc2-system-description.md'; Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'PCI-SCOPE';         Type = 'Statement';   Title = 'PCI DSS scope and segmentation statement';       Source = 'pci-scope.md';                Owner = 'System owner'; Review = 'Annual' }
        @{ Id = 'HIPAA-RISK-ANALYSIS'; Type = 'Record';    Title = 'HIPAA security risk analysis';                   Source = 'hipaa-risk-analysis.md';      Owner = 'Security official'; Review = 'Annual' }
        @{ Id = 'FERPA-HANDLING';    Type = 'Procedure';   Title = 'FERPA education-records handling and disclosure procedure'; Source = 'ferpa-handling.md'; Owner = 'Data owner'; Review = 'Annual' }

        # ---- Generated on every merge (never edited by hand) --------------
        @{ Id = 'GEN-SOA';           Type = 'Generated';   Title = 'Statement of Applicability (ISO/IEC 27001:2022 Annex A)'; Source = 'SoA';        Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-INVENTORY';     Type = 'Generated';   Title = 'Asset inventory';                                Source = 'Inventory';                   Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-POAM';          Type = 'Generated';   Title = 'Plan of action and milestones (every open gap)';  Source = 'Poam';                       Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-CHANGELOG';     Type = 'Generated';   Title = 'Change log (merged pull requests)';              Source = 'Changelog';                   Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-EVIDENCE';      Type = 'Generated';   Title = 'Evidence register (control to evidence)';        Source = 'Evidence';                    Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-SSP';           Type = 'Generated';   Title = 'System security plan (NIST SP 800-53 / 800-171)'; Source = 'Ssp';                        Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-CSF-PROFILE';   Type = 'Generated';   Title = 'NIST CSF 2.0 current profile';                   Source = 'CsfProfile';                  Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-POLICY';        Type = 'Generated';   Title = 'Azure Policy compliance results';                Source = 'Policy';                      Owner = 'System owner'; Review = 'Every deploy' }
        @{ Id = 'GEN-CIS';           Type = 'Generated';   Title = 'CIS Azure Foundations benchmark results';        Source = 'Cis';                         Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-SOC2-MATRIX';   Type = 'Generated';   Title = 'SOC 2 control matrix';                           Source = 'FrameworkMatrix:SOC2';        Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-PCI-MATRIX';    Type = 'Generated';   Title = 'PCI DSS requirement matrix';                     Source = 'FrameworkMatrix:PCI-DSS';     Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-HIPAA-MATRIX';  Type = 'Generated';   Title = 'HIPAA Security Rule safeguards matrix';          Source = 'FrameworkMatrix:HIPAA';       Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-800-171-MATRIX'; Type = 'Generated';  Title = 'NIST SP 800-171 Rev. 3 requirement matrix';      Source = 'FrameworkMatrix:NIST-800-171'; Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-MCSB-MATRIX';   Type = 'Generated';   Title = 'Microsoft cloud security benchmark v2 control matrix'; Source = 'FrameworkMatrix:MCSB';   Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-FERPA-MATRIX';  Type = 'Generated';   Title = 'FERPA requirement matrix';                      Source = 'FrameworkMatrix:FERPA';       Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-27017-MATRIX';  Type = 'Generated';   Title = 'ISO/IEC 27017:2015 cloud controls matrix';     Source = 'FrameworkMatrix:ISO27017';    Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'GEN-27701-MATRIX';  Type = 'Generated';   Title = 'ISO/IEC 27701:2019 Annex A and B controls matrix'; Source = 'FrameworkMatrix:ISO27701'; Owner = 'System owner'; Review = 'Every merge' }

        # ---- Existing repo documents linked as evidence -------------------
        @{ Id = 'REF-DR-RUNBOOK';    Type = 'Reference';   Title = 'Disaster recovery runbook and drill history';    Source = 'docs/03-dr-runbook.md';       Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'REF-BREAK-GLASS';   Type = 'Reference';   Title = 'Break-glass runbook (region and service outages)'; Source = 'docs/02-break-glass.md';   Owner = 'System owner'; Review = 'Every merge' }
        @{ Id = 'REF-CICD';          Type = 'Reference';   Title = 'CI/CD pipeline setup and operation';             Source = 'docs/01-cicd-setup.md';       Owner = 'System owner'; Review = 'Every merge' }
    )
}
