# ISMS scope, context and interested parties

> **Status: partly populated.** Facts about the deployed system are filled in; sections marked ☐ are completed in the phase shown.

## 1. Scope

The information security management system (ISMS) covers the
`azure-iac-lab` environment as described in {{link:SYS-DESCRIPTION}}: its
Azure resources in West US, Canada Central and North Central US, the Azure
DevOps project that changes them, and the self-hosted build agent.

**Exclusions:** Microsoft's datacenters and platform (inherited, see
{{link:STMT-SHARED-RESP}}); the ETSU identity tenant (managed by ETSU).

## 2. Context

- A single-operator environment, fully defined as code.
- Designed as if it holds education records (FERPA), health information
  (HIPAA) and cardholder data (PCI DSS).
- Budget ceiling: $100/month. Controls that cost more are documented as
  considered, with what would be done ({{link:REG-RISK-ACCEPT}}).

## 3. Interested parties

| Party | Interest |
|---|---|
| System owner | Security, availability, cost |
| ETSU (tenant owner) | Tenant policies, acceptable use, data governance |
| Data subjects (students, patients, cardholders - hypothetical) | Confidentiality, privacy rights |
| Regulators and assessors (HHS, Department of Education, PCI Council) | Legal and contractual compliance |
| Microsoft | Service terms, shared responsibility |

## 4. Legal, regulatory and contractual requirements

FERPA (34 CFR Part 99), HIPAA Security and Breach Notification Rules (45 CFR
Part 164), PCI DSS v4.0.1, ETSU policies. ☐ Confirm ETSU policies that apply
(phase C5).

## 5. Objectives

☐ Measurable security objectives (phase C5), e.g. zero unapproved changes,
100% of resources with diagnostic settings, drills pass.
