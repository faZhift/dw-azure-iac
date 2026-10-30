# What is real and what is simulated

> **Status: approved** by the system owner, 2026-10-15. Read this first. Changed only through pull requests, whenever something moves from simulated or designed to real.

This environment is a working security and compliance program for
**DW Security Services, LLC**, a fictional eDiscovery provider
({{link:ISMS-SCOPE}}). The company and its people are fictional. Its cloud
platform, its controls and the evidence behind them are real. This page sets
out the line between the two, so that every claim elsewhere in this site can
be weighed correctly.

## 1. Real: built, operated and evidenced

| Area | What a reviewer can check |
|---|---|
| Azure platform | Every resource is declared in Terraform and deployed by the pipeline: networks, databases, key vaults, storage, monitoring, the build runners ({{link:SYS-DESCRIPTION}}, {{link:GEN-INVENTORY}}) |
| Change control | Every change is a pull request with an automated dry run, a recorded approval and a pipeline deploy; drift detection on every merge, nightly until 2026-10-29 ({{link:PROC-CHANGE}}, {{link:GEN-CHANGELOG}}) |
| Policy enforcement | Azure Policy deny guardrails and report-only benchmark assignments, with live results ({{link:GEN-POLICY}}) |
| Logging and alerting | Diagnostic settings on every resource, 365-day audit retention, alerts to the owner ({{link:STD-LOGGING}}) |
| Recovery | A full disaster recovery drill between regions, with measured times ({{link:PLAN-BCDR}}, {{link:REF-DR-RUNBOOK}}) |
| Evidence | Dated, write-once snapshots of this site in two regions after every deploy |
| Risk and control catalog | The risk register and control catalog are code; the pipeline fails a change that breaks risk appetite or leaves a control without evidence ({{link:RISK-REGISTER}}, {{link:GEN-SSP}}) |
| Exercises | The incident response tabletop of 2026-10-15 was a real exercise of a fictional scenario ({{link:PLAN-IR}}) |
| The review platform (stage 07) | A running application on the real platform, with synthetic matters: a container and a key per matter, the ethical wall tested against every matter on every build, review without downloads, coding and audit events in append-only ledger tables, productions with Bates numbers and a privilege log delivered by expiring link, legal holds placed by PR and enforced by Azure, disposition with crypto-shredding and a destruction certificate ({{link:REG-DISPOSITION}}), and a disaster recovery drill of the app itself ({{link:SYS-DATA-FLOW}}, {{link:REF-DR-RUNBOOK}}) |
| The public showcase | Since 2026-10-29 the production review app is open to anyone with the link: the compliance site's public edition, the architecture and operations pages, a posture published nightly as a write-once file (until 2026-10-29), and the review platform itself, where every visitor works in a private sandbox that is discarded at sign-out ({{link:SYS-DESCRIPTION}}) |
| Owner attestations | Dated statements by the system owner (multi-factor authentication, training, policy acknowledgement), each recorded by pull request ({{link:POL-HR}}) |

## 2. Simulated: described as if real

| Area | How it appears |
|---|---|
| The company | Name, services, clients and departments ({{link:ISMS-SCOPE}}, {{link:ORG-ROLES}}) |
| People | Every role is held by one real person, the system owner. Other staff - forensic examiners, processing analysts, reviewers, sales, finance - are described, not hired |
| Role-specific training | Employees in HIPAA, FERPA and PCI DSS roles would complete that training and provide a certificate before access and yearly ({{link:POL-HR}}). It was **not completed as part of the lab** (owner, 2026-10-17): the owner's general security awareness training is real and recorded; the role modules are not, because the lab holds no such data |
| Sign-in to the review platform | Visitors pick a persona (reviewer, client attorney, case manager, auditor) instead of signing in: the university tenant forbids the app registrations that Microsoft Entra sign-in needs. What each persona may see and do is enforced by the server exactly as it would be for a signed-in user |
| Clients and matters | No real client exists. Contracts, business associate agreements and protective orders are described as the company would hold them ({{link:REG-BAA}}) |
| Forensics lab | Physical collection, imaging and evidence lockers are described as procedures; nothing physical exists beyond Microsoft's datacenters ({{link:SYS-DATA-FLOW}}) |
| Business figures | Headcount, downtime tolerances and impacts are planning assumptions approved by the owner ({{link:REC-BIA}}) |

## 3. Designed, not yet built

Intake verification and quarantine, and the processing sandbox (text
extraction, malware scanning, sensitive-data detection), are designed in
{{link:SYS-DATA-FLOW}} but outside the review platform's first version
(owner, 2026-10-17): the pipeline loads the synthetic documents directly,
and each document is checked against its SHA-256 on every read. The rest
of the platform moved to section 1 when it was built and proven (stage 07,
2026-10-17 to 2026-10-26).

## 4. Rules that keep the line honest

1. **A control is marked Implemented only on evidence a reviewer can check:**
   code, a pipeline run, an Azure result, or a dated owner attestation.
2. **A control that rests on simulated people or facilities is never marked
   Implemented** - for example, screening of forensic staff or physical
   evidence lockers. It stays documented as designed, with its gap or
   accepted risk.
3. **All client data is synthetic, generated by code.** No public collection
   containing real people's data is used, including the well-known Enron
   email set: public availability does not remove its data subjects'
   interests ({{link:POL-AUP}}).
4. **Real organizations are named only where they are real suppliers** of
   this environment: Microsoft and East Tennessee State University (ETSU)
   ({{link:REG-SUPPLIERS}}). Simulated suppliers are described by type.
5. Where a simulated department needs a control that Azure can enforce - a
   reviewer who cannot download, for example - stage 07 builds it and proves
   it with a test, so the control is real even though the reviewer
   is not.
