# Incident response (IR), awareness and training (AT), personnel security
# (PS) and physical protection (PE).
@{
    Controls = @(
        @{
            Id             = 'IR-4'
            Title          = 'Incident handling'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'The incident response plan (PLAN-IR, approved 2026-10-15) defines severities, detection from the platform''s own alerts, seven containment playbooks for an eDiscovery provider (account takeover, pipeline compromise, client data exposure, privileged production, ransomware, broken chain of custody, malware in collected data), breach determination, recovery through PLAN-BCDR, forensic evidence handling with SHA-256 into write-once storage, and lessons learned by PR. Tested by the first annual tabletop exercise (2026-10-15, "Wrong matter"): eight findings, four fixed in the plan the same day, four made stage 07 requirements.'
            Evidence       = @('doc:PLAN-IR', 'repo:compliance/incidents/2026-10-15-tabletop-wrong-matter.md', 'doc:REF-BREAK-GLASS', 'doc:PLAN-BCDR')
        }
        @{
            Id             = 'IR-6'
            Title          = 'Incident reporting'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'PLAN-IR section 3 sets who is told and by when for each kind of client data: the covered entity within 60 days at most as a HIPAA business associate (45 CFR 164.410), the school for FERPA records, the data owner under state laws, the client for card numbers (PCI DSS 12.10), counsel under protective orders, client agreements, the FBI for crime, ETSU and Microsoft for their parts. Rules from the 2026-10-15 tabletop: notify on time and supplement later; each client hears only about its own data; requests to courts go through client counsel. Each matter''s notification terms are recorded at intake; the contact list is kept current by the owner outside the repository (confirmed 2026-10-15).'
            Evidence       = @('doc:PLAN-IR', 'repo:compliance/incidents/2026-10-15-tabletop-wrong-matter.md', 'doc:REG-PROCESSING')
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
            Id             = 'PS-2'
            Title          = 'Position risk designation'
            Status         = 'Implemented'
            Responsibility = 'Customer'
            Implementation = 'Every position has a risk designation - high, moderate or low - that sets its screening before access; designations are reviewed every year and whenever a role changes (ORG-ROLES, section 6). The system owner, the only real person, is designated high; the screening actually completed is recorded in POL-HR (GAP-PS-SCREENING, under PS-3).'
            Evidence       = @('doc:ORG-ROLES', 'doc:POL-HR')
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
