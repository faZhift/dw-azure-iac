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
        }
        @{
            Id             = 'AT-2'
            Title          = 'Literacy training and awareness'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'The single operator completes ETSU''s annual information security awareness training: last completed 2026-10-10 (owner attestation, 2026-10-14, recorded in POL-HR); next due by 2027-10-10.'
            Evidence       = @('doc:POL-HR')
            Gaps           = @(
                @{ Id = 'GAP-AT-TRAINING'; Description = 'ETSU''s general awareness training is recorded (2026-10-10); role-specific content - HIPAA privacy and security, PCI DSS, FERPA - is not confirmed as part of it.'; Blocker = 'Organizational'; Cost = '$0 (free courses)'; RequiredBy = @('HIPAA', 'PCI-DSS', 'FERPA'); Remediation = 'Complete free role-specific modules (for example HHS HIPAA training, the PCI Security Standards Council awareness course, the US Department of Education FERPA training) and record each in POL-HR by PR.' }
            )
        }
        @{
            Id             = 'PS-3'
            Title          = 'Personnel screening'
            Status         = 'Partially implemented'
            Responsibility = 'Customer'
            Implementation = 'Owner attestation (2026-10-14, recorded in POL-HR): the only person with access is an ETSU student, identified through ETSU enrolment. No employment background check has been done.'
            Evidence       = @('doc:POL-HR')
            Gaps           = @(
                @{ Id = 'GAP-PS-SCREENING'; Description = 'Screening is ETSU student enrolment only: no employment background check (identity, criminal record, references), which PCI DSS and SOC 2 expect before access to sensitive data.'; Blocker = 'Organizational'; Cost = 'A commercial background check, roughly $30-80 (US), if one were commissioned'; RequiredBy = @('ISO27001', 'PCI-DSS', 'SOC2', 'NIST-800-53', 'NIST-800-171'); Remediation = 'A background check (through ETSU on employment, or a commercial provider) before any real regulated data is loaded - none is today: the environment is designed as if it held education, health and card data.' }
            )
        }
        @{
            Id             = 'PE-3'
            Title          = 'Physical access control'
            Status         = 'Inherited'
            Responsibility = 'Inherited'
            Implementation = 'Every component runs in Microsoft Azure datacenters; physical and environmental controls are Microsoft''s, attested in its ISO 27001, SOC 2 and PCI DSS reports (Service Trust Portal). The owner''s own devices are covered by the acceptable use policy.'
            Evidence       = @('doc:STMT-PHYSICAL', 'doc:STMT-SHARED-RESP', 'url:https://learn.microsoft.com/azure/security/fundamentals/physical-security', 'url:https://learn.microsoft.com/compliance/assurance/assurance-datacenter-physical-access-security', 'url:https://servicetrust.microsoft.com/')
        }
    )
}
