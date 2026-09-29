# Supplier and third-party register

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

| Supplier | Service | Data access | Assurance | Review |
|---|---|---|---|---|
| Microsoft | Azure (all resources), Microsoft Entra ID, Azure DevOps | Hosts all data | ISO 27001/27017/27018/27701, SOC 2, PCI DSS, HIPAA BAA (Service Trust Portal) | ☐ Annual |
| ETSU | Identity tenant, Azure Policy region restriction | Identities | University policies | ☐ Annual |
| HashiCorp | Terraform binary and provider registry | None (code only) | Pinned versions and checksums | On upgrade |
| Microsoft (winget) / package sources | Tool installation on the agent | None | Package signatures | On upgrade |

☐ Phase C5: collect current attestations and record the review.
