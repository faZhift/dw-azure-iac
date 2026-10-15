# SOC 2 system description (DC 200 structure)

> **Status: populated** (phase C5c, 2026-10-15). Updated for each reporting period; changed only through pull requests.

1. **Company and services.** DW Security Services, LLC (fictional) is an
   eDiscovery service provider for law firms and corporate legal
   departments: collection with chain of custody, processing, review
   hosting, production, and legal holds with defensible disposition
   ({{link:ISMS-SCOPE}}). The system is the Azure platform that delivers
   these services and the pipeline that changes it ({{link:SYS-DESCRIPTION}}).

2. **Principal service commitments and system requirements** (trust
   services criteria: security, availability, confidentiality, processing
   integrity, privacy):
   - *Security:* client data protected from unauthorized access; access per
     matter, MFA, least privilege, every action logged ({{link:POL-ISP}}).
   - *Confidentiality:* client data used only for its matter, never shared
     across matters or clients, destroyed with a certificate at matter close
     ({{link:STD-RETENTION}}).
   - *Processing integrity:* evidence provably unaltered from intake to
     production (SHA-256 chain of custody).
   - *Availability:* recovery within 2 hours, losing at most 1 hour of data
     ({{link:PLAN-BCDR}}).
   - *Privacy:* processing only on client instructions ({{link:POL-PRIVACY}}).

3. **Components:** infrastructure, software, people, data, processes - see
   {{link:SYS-DESCRIPTION}} and {{link:GEN-INVENTORY}}. People: the
   company's departments and roles are in {{link:ORG-ROLES}}; in this lab one
   person holds every role ({{link:STMT-REAL-SIMULATED}}).

4. **Incidents during the period:** none. One tabletop exercise
   (2026-10-15, {{link:PLAN-IR}}).

5. **Complementary user entity controls (CUECs)** - what clients must do for
   the controls to work:
   - Give accurate matter, custodian and collection details at intake, with
     a manifest the intake can be verified against.
   - State each matter's legal and contractual terms - protective orders,
     notification deadlines, residency limits - at intake.
   - Manage their own users' access requests and tell us promptly when a
     user leaves the matter.
   - Review productions before they are served, and instruct us in writing
     on privilege, redaction and holds.
   - Tell us when a legal hold is released and how data should be returned
     or destroyed.

6. **Complementary subservice organization controls (CSOCs):** Microsoft
   (physical security, platform, hosting - carved out) and ETSU (identity
   tenant) - {{link:STMT-SHARED-RESP}}, {{link:REG-SUPPLIERS}}.

7. **Significant changes during the period:** {{link:GEN-CHANGELOG}}.
