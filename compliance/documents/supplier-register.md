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
