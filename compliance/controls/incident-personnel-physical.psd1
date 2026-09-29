# Incident response (IR), awareness and training (AT), personnel security
# (PS) and physical protection (PE).
@{
    Controls = @(
        @{
            Id             = 'IR-4'
            Title          = 'Incident handling'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Outage handling is documented (break-glass and DR runbooks); security incident handling is a wireframe.'
            Evidence       = @('doc:PLAN-IR', 'doc:REF-BREAK-GLASS')
            Gaps           = @(
                @{ Id = 'GAP-IR-PLAN'; Description = 'No security incident response plan or tested procedure.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'HIPAA', 'NIST-800-53', 'NIST-800-171', 'NIST-CSF', 'FERPA'); Remediation = 'Phase C5: plan with detection, containment, eradication, recovery, evidence handling and lessons learned; an annual tabletop exercise recorded as a PR.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.5.24', 'A.5.25', 'A.5.26', 'A.5.27', 'A.5.28'); 'NIST-CSF' = @('RS.MA-01', 'RS.AN-03'); 'NIST-800-171' = @('03.06.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'IR-6'
            Title          = 'Incident reporting'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Breach-notification duties (HIPAA 60 days to individuals and HHS; card brands and acquirer for PCI; FERPA disclosure records; ETSU''s incident process) are listed in the incident response wireframe.'
            Evidence       = @('doc:PLAN-IR')
            Gaps           = @(
                @{ Id = 'GAP-IR-NOTIFY'; Description = 'Notification contacts and timelines not yet defined.'; Blocker = 'Planned'; Cost = '$0'; RequiredBy = @('HIPAA', 'PCI-DSS', 'FERPA', 'ISO27001', 'NIST-800-171'); Remediation = 'Phase C5.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.6.8', 'A.5.5'); 'NIST-CSF' = @('RS.CO-02', 'RS.CO-03'); 'NIST-800-171' = @('03.06.02') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'AT-2'
            Title          = 'Literacy training and awareness'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'The single operator''s training is an owner attestation.'
            Evidence       = @('doc:POL-HR')
            Gaps           = @(
                @{ Id = 'GAP-AT-TRAINING'; Description = 'No recorded annual security awareness training (including HIPAA, PCI and FERPA content).'; Blocker = 'Organizational'; Cost = '$0 (ETSU and free courses)'; RequiredBy = @('ISO27001', 'SOC2', 'PCI-DSS', 'HIPAA', 'NIST-800-53', 'NIST-800-171', 'NIST-CSF', 'FERPA'); Remediation = 'Owner completes annual training; completion recorded in a PR (date, course, certificate reference).' }
            )
            Mappings       = @{ 'ISO27001' = @('A.6.3'); 'NIST-CSF' = @('PR.AT-01'); 'NIST-800-171' = @('03.02.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'PS-3'
            Title          = 'Personnel screening'
            Status         = 'Planned'
            Responsibility = 'Customer'
            Implementation = 'Owner attestation template.'
            Evidence       = @('doc:POL-HR')
            Gaps           = @(
                @{ Id = 'GAP-PS-SCREENING'; Description = 'No recorded background screening for people with access.'; Blocker = 'Organizational'; Cost = 'Background check fee, if not already covered by ETSU'; RequiredBy = @('ISO27001', 'PCI-DSS', 'SOC2', 'NIST-800-53', 'NIST-800-171'); Remediation = 'Record the owner''s screening (e.g. ETSU employment screening) as an attestation.' }
            )
            Mappings       = @{ 'ISO27001' = @('A.6.1'); 'NIST-CSF' = @('GV.RR-04'); 'NIST-800-171' = @('03.09.01') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
        @{
            Id             = 'PE-3'
            Title          = 'Physical access control'
            Status         = 'Inherited'
            Responsibility = 'Inherited'
            Implementation = 'Every component runs in Microsoft Azure datacenters; physical and environmental controls are Microsoft''s, attested in its ISO 27001, SOC 2 and PCI DSS reports (Service Trust Portal). The owner''s own devices are covered by the acceptable use policy.'
            Evidence       = @('doc:STMT-PHYSICAL', 'doc:STMT-SHARED-RESP')
            Mappings       = @{ 'ISO27001' = @('A.7.1', 'A.7.2', 'A.7.3', 'A.7.4'); 'NIST-CSF' = @('PR.AA-06'); 'NIST-800-171' = @('03.10.07') }
            MappingSource  = 'Author judgement; to verify against official crosswalks (C1c)'
        }
    )
}
