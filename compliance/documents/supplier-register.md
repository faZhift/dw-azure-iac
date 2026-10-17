# Supplier and third-party register

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

| Supplier | Service | Data access | Assurance | Review |
|---|---|---|---|---|
| Microsoft | Azure (all resources), Microsoft Entra ID, Azure DevOps | Hosts all data | ISO 27001/27017/27018/27701, SOC 2, PCI DSS, HIPAA BAA (Service Trust Portal) | Annual (2026-10-15) |
| ETSU | Identity tenant, Azure Policy region restriction | Identities | University policies | Annual (2026-10-15) |
| HashiCorp | Terraform binary and provider registry | None (code only) | Pinned versions and checksums | On upgrade |
| Microsoft (winget) / package sources | Tool installation on the agent | None | Package signatures | On upgrade |

The company's simulated suppliers - staffing agencies for contract
reviewers, a secure courier and forensic tool vendors - are described with
their criticality in {{link:REC-BIA}}; they are not reviewed here because
they do not exist ({{link:STMT-REAL-SIMULATED}}).

## Annual review

Each year, for each supplier that can reach client data: confirm the
service and data access are still as listed; read its current assurance
reports (period covered, auditor's opinion, exceptions, and the
complementary controls it expects of us); check our agreements still
apply; record the result here by pull request.

| Date | Supplier | Result |
|---|---|---|
| 2026-10-15 | Microsoft | Services and data access unchanged. Microsoft publishes ISO/IEC 27001, 27017, 27018 and 27701 certification, SOC 1/2/3 Type 2 reports, a PCI DSS attestation and a HIPAA business associate agreement for Azure, Entra ID and Azure DevOps (Microsoft compliance offerings). **Not yet done:** reading the reports themselves (Service Trust Portal sign-in) and confirming the business associate agreement covers the Azure for Students offer - GAP-SA-SUPPLIER-REVIEW. Complementary controls Microsoft expects of customers are this program's own controls ({{link:STMT-SHARED-RESP}}) |
| 2026-10-15 | ETSU | Identity tenant and region policy unchanged; ETSU's MFA evidenced (2026-10-14); two tenant administrators' root access is an accepted exception ({{link:REG-RISK-ACCEPT}}) |
| 2026-10-15 | HashiCorp, package sources | Code only, no data access; versions pinned with checksums in every lock file |
| 2026-10-16 | Microsoft Azure | Bridge letter dated 2026-10-05: no material changes, from 2026-07-01 to 2026-09-30, to the controls in the 2026 Azure + Dynamics 365 + Online Services SOC 1 and SOC 2 Type 2 reports. The letter starts on 2026-07-01, so it extends a report ending 2026-06-30; the report in hand (next row) ends 2026-03-31, which leaves **2026-04-01 to 2026-06-30 without evidence**. The owner confirmed on 2026-10-16 that these are the most recent Azure report and bridge letter on the Service Trust Portal, so the report the letter extends is not yet published; the gap is Microsoft's timing, recorded and rechecked (GAP-SA-SUPPLIER-REVIEW) |
| 2026-10-16 | Microsoft Azure | SOC 2 Type 2 report (Azure + Dynamics 365 + Online Services, Public & Government), 2025-04-01 to 2026-03-31, by Deloitte & Touche LLP: **unqualified opinion** on security, availability, processing integrity and confidentiality; no subservice organizations. **Seven testing exceptions**, each found in a sample and each answered by management: internal secrets and platform keys rotated late (DS-1); annual Security Development Lifecycle reviews late for 9 of 23 services (SDL-1), and in one service a late threat model, a skipped code scan and slow security-bug fixes (SDL-2); physical locks not maintained at 2 of 20 datacenters (PE-4); vulnerabilities not fixed on time in 2 of 27 services (VM-6); one datacenter's continuity test outside its annual cadence (BC-8); one asset classification review not done (SOC2-1). **Assessment:** none changes a risk rating here - all are inside Microsoft, sampled, and remediated or mitigated - but VM-6, PE-4 and BC-8 are why this platform does not depend on one region ({{link:PLAN-BCDR}}), and DS-1 is why it holds no keys of its own to rotate. **Complementary user entity responsibilities:** Microsoft lists about 60, most for services not used here. Those that apply are met: removing access on role change and supervising access (quarterly access review, {{link:POL-ACCESS}}); reviewing account activity (security-change alerts, 365-day logs); protecting credentials and secrets (key-less data access, write-only secrets); choosing encryption; continuity plans and redundancy (backup-and-restore by design, {{link:PLAN-BCDR}}); patching what is installed (the scanned golden agent image); secure development (Checkov and plan review on every pull request, {{link:PROC-CHANGE}}); reporting incidents to Microsoft ({{link:PLAN-IR}}). **One is not met: locking a workstation after inactivity** (NIST SP 800-53 AC-11, not yet in the control catalog) - added to GAP-SA-SUPPLIER-REVIEW |
| 2026-10-16 | Microsoft Azure DevOps | SOC 2 Type 2 report, 2024-10-01 to 2025-09-30, by Deloitte & Touche LLP: unqualified opinion on security, availability, processing integrity and confidentiality (and Germany's C5 catalogue); no exceptions noted in the tests of controls. Azure is its carved-out subservice organization. **Its one complementary user entity control** - the customer supervises access to its data in Azure DevOps - is met from 2026-10-16 by the quarterly access review, which now lists Azure DevOps groups and Library permissions and checks ({{link:POL-ACCESS}}). The period ended over a year ago: read the report for the year to 2026-09-30, or its bridge letter, when Microsoft publishes it (expected about mid-November 2026) |
| 2026-10-17 | Microsoft Azure | Follow-up on the SOC 2 report's complementary user entity responsibilities. **The one not met is now met:** the workstation locks after 5 minutes without input (machine inactivity limit 300 seconds). AC-11 is now in the control catalog ({{link:REG-CHANGES-MANUAL}}) |
| 2026-10-16 | Microsoft - HIPAA business associate agreement | **Not available for this subscription** (owner's determination). Microsoft offers the agreement by default through its Data Protection Addendum to customers under its commercial agreements; the Azure for Students offer terms name no Data Protection Addendum, limit use to education and non-commercial work, and forbid using the benefit to provide services to others. No protected health information may be loaded here; a real deployment needs a commercial subscription where the addendum applies ({{link:REG-BAA}}) |
