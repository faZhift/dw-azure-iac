# Cloud shared-responsibility statement

> **Status: populated** from the deployed system. It changes only through pull requests, in the same PR as the change it describes.

All services in scope are platform-as-a-service (PaaS) or networking; no
virtual machines exist.

| Area | Microsoft | This environment | ETSU |
|---|---|---|---|
| Physical datacenters, hardware, hypervisor | ✔ | | |
| Platform patching (SQL engine, storage, Key Vault) | ✔ | | |
| Encryption at rest (platform keys), time sync | ✔ | | |
| Identity provider, MFA, conditional access | | | ✔ |
| Configuration of every resource | | ✔ | |
| Network rules, access control, logging | | ✔ | |
| Data classification and handling | | ✔ | |
| Backups policy and DR testing | shared | ✔ | |

Microsoft's own attestations (ISO/IEC 27001, 27017, 27018, 27701, SOC 2 Type
II, PCI DSS, HIPAA BAA) are available on the Microsoft Service Trust Portal.
They are reviewed every year and the review is recorded in
{{link:REG-SUPPLIERS}} (first record 2026-10-15; GAP-SA-SUPPLIER-REVIEW).
