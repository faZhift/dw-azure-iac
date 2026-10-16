# Business associate agreements (HIPAA)

> **Status: populated** (phase C5c, 2026-10-15). Changed in the same pull request as any agreement signed, renewed or ended.

DW Security Services, LLC is a **business associate** of covered entities
whose records it handles in a matter, and Microsoft is in turn the
company's **subcontractor** business associate for hosting
(45 CFR 164.502(e), 164.504(e)).

## Upstream: clients (covered entities)

| Client | Agreement | Key terms | Status |
|---|---|---|---|
| None yet | - | Each agreement must at least: limit use to the matter; require safeguards; require breach reporting to the client without unreasonable delay and within 60 days - or the agreement's shorter term ({{link:PLAN-IR}}); flow obligations down to subcontractors; return or destroy ePHI at the end | No client data is loaded |

## Downstream: subcontractors

| Business associate | Agreement | Status |
|---|---|---|
| Microsoft (Azure, Microsoft Entra ID, Azure DevOps) | Microsoft's HIPAA business associate agreement, offered through the Microsoft Products and Services Data Protection Addendum for in-scope services | **Not available for this subscription** (owner's determination, 2026-10-16): the Azure for Students offer terms name no Data Protection Addendum and limit use to education and non-commercial work. No ePHI may be loaded here; a production deployment runs under a commercial subscription, where the addendum - and with it the agreement - applies by default ({{link:REG-SUPPLIERS}}) |
