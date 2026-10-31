# PCI DSS scope and segmentation statement

> **Status: approved** by the system owner, 2026-10-15 (phase C5c). Re-confirmed every year and with any change to how card data can enter the platform.

## 1. How card data reaches us

DW Security Services, LLC **takes no card payments** (clients are invoiced).
Card numbers (primary account numbers, PANs) reach us only **incidentally**,
inside client collections - a spreadsheet, an email, a scanned receipt.

## 2. Stance (owner's decision, 2026-10-15): detect and redact

- **Processing detects PANs** (pattern plus check-digit validation) in every
  collection.
- A matter where PANs are found is classified **"cardholder"**
  ({{link:POL-DATA}}) and handled to PCI DSS controls for as long as it
  holds them.
- **Productions redact PANs** unless the client's counsel instructs
  otherwise in writing for a specific document - and that instruction is
  recorded.
- Review screens show PANs masked (first six and last four digits at most).
- Sensitive authentication data (full track data, card verification codes,
  PINs) found in a collection is flagged to the client; it is never kept
  after processing beyond the original evidence, which must stay unaltered
  for chain of custody.

## 3. Cardholder data environment (CDE)

| | |
|---|---|
| In scope when a "cardholder" matter exists | That matter's storage and database records, the processing compute that touched them, the review application, and the identities and pipeline that administer them |
| Out of scope | Dev and test (never hold client data); the compliance evidence store; matters without PANs - **separated by per-matter storage and access** (stage 07) |
| Network segmentation (implemented) | Dev and prod are separate networks and databases (test was too, until wind-down W-4); NSGs deny every flow not explicitly required; data services admit only named subnets ({{link:SYS-DESCRIPTION}}) |

## 4. To complete with stage 07

- Done (2026-10-26): {{link:SYS-DATA-FLOW}} is as built, and separation
  between matters is tested in the application on every build.
- To do before a cardholder matter: segmentation at the storage layer - an
  identity per matter, and a test proving one matter's identity can't
  reach another's container (GAP-PL-MATTER-ISOLATION).
- External vulnerability scans and penetration testing (GAP-RA-ASV,
  GAP-RA-PENTEST, budget - {{link:REG-RISK-ACCEPT}}).
