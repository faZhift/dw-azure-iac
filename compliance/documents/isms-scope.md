# ISMS scope, context and interested parties

> **Status: approved** by the system owner, 2026-10-15 (phase C5a). Changed only through pull requests; re-approved every year.

## 1. The organization

**DW Security Services, LLC** is an eDiscovery service provider for law firms
and corporate legal departments in litigation, investigations and regulatory
requests. *The company is fictional: it gives this lab a real business to
protect, so every risk and control follows from what the business does. All
client data used is synthetic.*

| Service | What it involves |
|---|---|
| Collection and ingestion | Forensic intake of electronically stored information (ESI) with **chain of custody**: a SHA-256 hash at intake, verified at every step |
| Processing | De-duplication, text extraction, OCR, and detection of sensitive data (personal, health, card numbers) |
| Review hosting | Attorney review per matter - client attorneys and contract reviewers - with privilege and confidentiality designations |
| Production | Numbered exports to opposing counsel or regulators, delivered by expiring links |
| Legal holds and disposition | Matter data held unchanged while a hold applies; certified destruction when the matter closes |

## 2. Scope

The information security management system (ISMS) covers the platform that
delivers these services, as described in {{link:SYS-DESCRIPTION}}: its
Azure resources in West US, Canada Central and North Central US, the Azure
DevOps project that changes them, the Managed DevOps Pools that run the
pipeline, and the owner's PC that runs tier-0 changes. The review and
processing application itself is built in stage 07; until then **no client
data is loaded** (see {{link:RISK-REGISTER}}).

**Exclusions:** Microsoft's datacenters and platform (inherited, see
{{link:STMT-SHARED-RESP}}); the ETSU identity tenant (managed by ETSU);
clients' own systems before collection.

## 3. Context

- **Client data varies by matter**, and the matter decides which rules apply:

| Data found in a matter | Regime | The company's role |
|---|---|---|
| Medical records (health-care litigation) | HIPAA Security and Breach Notification Rules | Business associate of the client (a covered entity), under a business associate agreement |
| Student records (university clients) | FERPA | Contractor acting for the school, under its direct control |
| Personal data | State privacy and breach-notification laws | Processor for the client |
| Trade secrets, intellectual property | Protective orders ("Attorneys' Eyes Only") | Custodian under the order |
| Card numbers found in collections | PCI DSS | Detected and redacted in processing; such matters are classified "cardholder" and handled to PCI DSS controls. The company takes no card payments itself |
| Privileged communications | Court rules on privilege | Protects privilege designations through review and production |

- **Clients' security questionnaires** expect ISO/IEC 27001 and SOC 2 Type 2,
  which is why the program is built to those standards.
- A complete eDiscovery provider on paper - client services, forensics,
  processing, hosting and review, managed review, support, platform
  engineering, security, legal, finance and sales ({{link:ORG-ROLES}}) - run
  in this lab by one person who holds every role
  ({{link:STMT-REAL-SIMULATED}}).
- **Data residency:** the lab is limited to its subscription's allowed
  regions, so disaster-recovery copies are in Canada Central. A US-only
  client would need US-only primary and recovery regions
  (GAP-CM-RESIDENCY).
- Budget ceiling: one $100 Azure for Students credit for 12 months (planned as $100 a month until 2026-10-29; now wound down to about $1 a month, ADR-0016). Controls that cost more are documented as
  considered, with what would be done ({{link:REG-RISK-ACCEPT}}).

## 4. Interested parties

| Party | Interest |
|---|---|
| Clients (law firms, corporate legal departments) | Confidentiality of matter data, defensible chain of custody, deadlines met, contract and questionnaire terms |
| Courts and opposing parties | Integrity of evidence and productions; protective orders honoured |
| Data subjects in client data (patients, students, employees, consumers) | Confidentiality, privacy rights, breach notification |
| Regulators (HHS, Department of Education, state attorneys general) | Legal compliance |
| Payment card brands (through clients) | Card data protected or redacted |
| Contract reviewers | Clear rules of use, access to the matters they work on |
| ETSU (tenant owner) | Tenant policies, acceptable use |
| Microsoft | Service terms, shared responsibility |
| System owner | Security, availability, cost |

## 5. Legal, regulatory and contractual requirements

HIPAA (45 CFR Parts 160 and 164, as a business associate), FERPA (34 CFR
Part 99), PCI DSS v4.0.1 for "cardholder" matters, state breach-notification
laws, court orders (protective orders, legal holds), client contracts and
business associate agreements, and ETSU's policies for use of its tenant.

Industry guidance followed: ISO/IEC 27037 (digital evidence), ISO/IEC 27050
(electronic discovery), the Electronic Discovery Reference Model (EDRM),
The Sedona Principles and NIST SP 800-86 ({{link:SYS-DATA-FLOW}}).

## 6. Objectives (measured)

| Objective | Measure | Where it is evidenced |
|---|---|---|
| No unapproved change | Every nightly drift run "No changes" (2026-10-06 to 2026-10-29), then every merge's plan; every change a merged PR | Pipeline history, {{link:GEN-CHANGELOG}} |
| Every resource logged | Every Terraform resource type mapped and given its diagnostic setting; the completeness check passes | {{link:STD-LOGGING}}, `compliance/resource-map.psd1` |
| Policy compliance held | 100% compliant or exempt on every assignment; a regression emails the owner within the hour | {{link:GEN-POLICY}} |
| Recovery works | Disaster-recovery drill passes at least yearly | {{link:PLAN-BCDR}} |
| Access stays minimal | Quarterly access review signed off | {{link:POL-ACCESS}} |
| Risks within appetite | No residual score of 15 or more; every exception has a recorded gap | {{link:RISK-REGISTER}} |
| Within budget | Monthly spend under $100 | Budget alerts |
