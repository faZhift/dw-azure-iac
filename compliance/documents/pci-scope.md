# PCI DSS scope and segmentation statement

> **Status: wireframe.** The structure is final; sections marked ☐ are completed in the phase shown, in the same pull request as the work they describe.

## 1. Design assumption
Cardholder data (CHD) would be stored only in prod's SQL database. ☐ No
application exists yet; the cardholder data environment (CDE) boundary is
defined in stage 07.

## 2. Segmentation (implemented)
Dev and test are separate networks and databases and never hold CHD; NSGs
deny all flows not explicitly required ({{link:SYS-DESCRIPTION}}).

## 3. To complete
☐ CDE data-flow diagram · ☐ segmentation testing · ☐ PAN storage decision
(tokenization preferred) · ☐ ASV and penetration testing
({{link:REG-RISK-ACCEPT}}).
