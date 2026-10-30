# Information security policy

> **Status: approved** by the system owner, 2026-10-15 (phase C5a). Changed only through pull requests; reviewed and re-approved every year.

## 1. Purpose and commitment

DW Security Services, LLC holds other organizations' evidence: their trade
secrets, privileged communications, and the personal, health and education
records of people who are not our clients ({{link:ISMS-SCOPE}}). Clients and
courts trust us to keep that data confidential, to prove it was never
altered, and to deliver it on time.

The system owner, as the company's management, commits to:

- protect the **confidentiality, integrity and availability** of client data
  and of the platform that handles it;
- keep the **chain of custody** of evidence provable from intake to
  production and disposition;
- meet our **legal, regulatory and contractual duties** - HIPAA as a business
  associate, FERPA, PCI DSS for cardholder matters, state privacy laws, court
  orders and client agreements;
- manage risk within a **low appetite** ({{link:RISK-METHOD}}), and record
  honestly what is not yet met and why ({{link:REG-RISK-ACCEPT}});
- provide the resources the program needs within the company's budget, and
  **improve** it continually through audits, reviews and lessons learned.

## 2. Principles (practised and enforced)

- Everything as code, changed only by reviewed pull requests ({{link:PROC-CHANGE}}); changes made any other way are detected when a merge re-plans the root (nightly from 2026-10-06 to 2026-10-29).
- Identity over secrets: no passwords for data access; just-in-time data roles ({{link:POL-ACCESS}}).
- Least privilege and separation of tiers: the pipeline cannot change its own permissions.
- Deny by default on networks; firewalls on every data service.
- Preventive guardrails: Azure Policy refuses insecure settings, whoever applies them.
- Every resource logged, and logs kept for a year ({{link:STD-LOGGING}}).
- Any single region may fail without stopping change or recovery ({{link:PLAN-BCDR}}).
- Client data only on a platform whose controls exist and are evidenced.

## 3. Roles and responsibilities

The company's departments, leadership roles, access by role and
separation-of-duties rules are in {{link:ORG-ROLES}}. In this lab one
person, the system owner, holds every role below; the separation-of-duties
consequences are accepted with compensating controls
({{link:REG-RISK-ACCEPT}}).

| Role | Responsibilities |
|---|---|
| System owner (management) | Approves policies, risk acceptances and the annual management review; provides resources |
| Information security officer | Runs the ISMS, the risk register, access reviews and internal audit |
| HIPAA security official and privacy official | Business-associate duties: safeguards, risk analysis, breach notification to covered entities |
| Data owner | Classifies data and matters; decides retention and disposition with the client |
| Contract reviewers (stage 07) | Use matter data only as assigned and under {{link:POL-AUP}}; report incidents |

## 4. Supporting policies

{{link:POL-ACCESS}} · {{link:POL-DATA}} · {{link:POL-PRIVACY}} · {{link:POL-HR}} ·
{{link:POL-AUP}} · {{link:STD-CRYPTO}} · {{link:STD-LOGGING}} · {{link:STD-SECDEV}} ·
{{link:STD-RETENTION}}

## 5. Compliance and exceptions

Breaches of this policy are handled under {{link:PLAN-IR}}. An exception is
allowed only when recorded as a gap in the control catalog - with its
blocker, cost and what would be done - and, if it leaves a risk in the
exception band, linked from the {{link:RISK-REGISTER}}.

## 6. Review

Reviewed and re-approved every year in the management review
({{link:REC-MGMT-REVIEW}}), and whenever the business, its clients' data or
the platform change significantly. Approval is recorded as the merged pull
request.
