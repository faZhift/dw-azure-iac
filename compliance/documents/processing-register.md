# Record of processing activities (PII)

> **Status: populated** (phase C5c, 2026-10-15). Changed in the same pull request as any new processing activity, data type, location or subprocessor.

| Activity | Role | Data categories | People | Purpose | Location | Retention | Status |
|---|---|---|---|---|---|---|---|
| Matter data: collection, processing, review hosting, production | Processor / business associate / school official | Whatever the client's collection holds: contact and identity data, communications, employment, financial, health (PHI), education records, card numbers (redacted) | Custodians, and anyone named in their documents | The client's legal matter | West US; recovery copies Canada Central | Matter life, then certified destruction ({{link:STD-RETENTION}}) | Planned - stage 07; **no client data loaded** |
| Platform users (reviewers, client users) | Controller | Name, work email, Entra ID, matter assignments, conflict declarations, acknowledgements | Reviewers, client users | Access control, accountability | Microsoft Entra ID (ETSU tenant); stage 07 user register | Engagement plus 1 year | Planned - stage 07 |
| Activity and audit logs | Controller (for the client, as processor) | User ID, IP address, time, action, resource | Owner, pipeline identities, future users | Security, audit, evidence of handling | Log Analytics (West US, Canada Central) | 365 days (prod, platform); 30 days (dev, test) | Live |
| Operator account | Controller | ETSU identity, sign-in records | System owner | Running the platform | ETSU tenant; Azure | Account life | Live |
| Notification and client contacts | Controller | Names, roles, phone and email of contacts | Client counsel, ETSU, Microsoft, law enforcement contacts | Incident response and client service | Owner's records - **never in this repository** | While current | Live (owner-confirmed, 2026-10-15) |

No processing relies on consent from the people in the data; client
processing rests on the client's instructions and its own legal basis
({{link:POL-PRIVACY}}).
