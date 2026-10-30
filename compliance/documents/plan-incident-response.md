# Incident response and breach notification plan

> **Status: approved** by the system owner, 2026-10-15 (phase C5b). Tested by a tabletop exercise every year; changed only through pull requests, and after every real incident's lessons learned.

This plan is how DW Security Services, LLC handles a security incident on
its platform or in client data ({{link:ISMS-SCOPE}}). As an eDiscovery
provider we hold other organizations' evidence, so an incident is also a
**legal event** for our clients: notification clocks start at discovery,
evidence must be preserved defensibly, and privilege must be protected.

## 1. Definitions and severity

- **Event:** anything observable - an alert, a failed login, a report.
- **Incident:** an event that threatens the confidentiality, integrity or
  availability of client data or the platform, or breaks a policy.
- **Breach:** unauthorized acquisition, access, use or disclosure of
  protected data (HIPAA, state laws), or an unauthorized disclosure of
  education records (FERPA). Every breach is an incident; whether an
  incident is a breach is decided in step 2.5 and recorded.

| Severity | Examples | Response |
|---|---|---|
| **SEV1** critical | Client data confirmed exposed or exfiltrated; evidence integrity lost; ransomware; owner account taken over | Start immediately, any hour; client counsel informed the same day |
| **SEV2** high | Suspected unauthorized access, not yet confirmed; a privileged document produced; service down with a court deadline within 72 hours | Start within 4 hours |
| **SEV3** medium | Contained security event with no data impact (blocked attack, policy regression, drift) | Next working day |
| **SEV4** low | Informational, false positive | Record and close |

## 2. Phases

### 2.1 Preparation

- Everything is code and recoverable ({{link:PLAN-BCDR}}); break-glass access
  is documented ({{link:REF-BREAK-GLASS}}).
- Logs from every resource are kept 365 days ({{link:STD-LOGGING}}); evidence
  snapshots are write-once.
- Contacts for clients, ETSU's information security office, Microsoft
  support and law enforcement are kept in the owner's records - **never in
  this repository** (no personal contact data in code).
- **Each matter's notification terms are recorded at intake** - protective
  order, client agreement, business associate agreement - with their
  deadlines, so the shortest one is known on day one (tabletop finding F7).
- **Conflicts check before anyone is assigned to a matter**; a reviewer with
  a conflict is walled off from that client's matters (F8).
- Annual tabletop exercise (section 5).

### 2.2 Detection and analysis

| Source | What it catches |
|---|---|
| `alert-iaclab-security-changes` | Role assignments, PIM eligibility and activation requests, SQL Entra admin and firewall changes, policy and lock changes, deletions of key resources |
| Nightly "SQL firewall rules are only Terraform's" (until 2026-10-29) | A SQL firewall rule added outside Terraform (the drift plan can't see unmanaged children; IR-2026-001) |
| `alert-iaclab-security-denials` | Failed SQL logins, denied secret access, refused state or evidence requests, Azure Policy denials |
| `alert-iaclab-policy-noncompliant` | Any resource falling out of compliance (hourly) |
| Failed-run email (a merge's plan; nightly drift until 2026-10-29) | Any change made outside the pipeline |
| `alert-iaclab-log-daily-cap`, budget alerts | Runaway volume or cost - possible abuse |
| Microsoft Service Health, Defender for Cloud | Platform incidents, security recommendations |
| Reports | Clients, reviewers, ETSU, Microsoft, the public |

On any alert: open an **incident record** (section 4), set a provisional
severity, and ask: *what data, which matters and clients, since when, still
happening?*

### 2.3 Containment (playbooks)

Containment may use the portal or CLI under the break-glass procedure when
waiting for a pull request would let harm continue; every such action is
written in the incident record and reconciled into Terraform by PR
afterwards (the next merge's plan of that root flags it until then).

| Playbook | First actions |
|---|---|
| **A. Owner account compromised** | Sign out all sessions and reset the password through ETSU; re-register MFA; review the Activity Log and role assignments since the suspected start; pause the pipeline; rotate Library secrets; ask ETSU's security office to investigate the tenant side |
| **B. Pipeline or identity compromised** | Disable the pipeline in Azure DevOps; disable the pipeline identities' federated credentials (tier 0, break-glass if needed); compare the latest plans and applies against approved PRs |
| **C. Client data exposed** (cross-matter access, misdirected production, external breach) | **First:** preserve the access logs (section 4), open the incident record, tell whoever reported it to stop and keep it confidential, and take their written account (F2). Then revoke links and access for the affected matters; identify exactly which documents, matters, clients and data types were exposed - this drives notification (section 3). Copies outside the platform: log which files (hashes), then obtain a **signed destruction certification** (F4). A person exposed who has a conflict with the data's owner is removed from both matters at once and walled off; the owner's counsel is told (F8) |
| **D. Privileged document produced** | Notify client counsel at once so they can send a clawback notice (Federal Rule of Civil Procedure 26(b)(5)(B)) and rely on Federal Rule of Evidence 502(b) or a 502(d) order; record when it was found and what was done - promptness matters to the court |
| **E. Ransomware or destructive attack** | Contain access (firewalls are already deny-by-default; remove the attacker's roles); preserve evidence before restoring; rebuild from code and restore data from backups and state versions ({{link:PLAN-BCDR}}); report to the FBI; no ransom decision without counsel and law enforcement |
| **F. Chain of custody broken** | Stop processing of the affected matter; preserve logs and hashes; document the gap precisely for client counsel, who decides what to tell the court |
| **G. Malware in collected data** | Quarantine the matter's data; keep processing isolated; scan and re-ingest from the client's source if needed |

### 2.4 Eradication and recovery

Remove the cause (credential, vulnerable setting, malicious change) by pull
request; rebuild rather than clean where possible; restore service per
{{link:PLAN-BCDR}}; watch the affected area closely for 30 days.

### 2.5 Breach determination

Decide, and record why: was protected data acquired, accessed, used or
disclosed without authorization? For health information, assess the four
HIPAA factors (nature and extent of the data, who received it, whether it
was actually viewed or taken, how far the risk was mitigated); a breach is
presumed unless that assessment shows a low probability of compromise.
Encrypted data whose keys were not exposed is not a breach under HIPAA and
most state laws.

### 2.6 Lessons learned

Within two weeks of closing a SEV1 or SEV2: what happened, what worked, what
to change. Every change is a pull request - including re-scoring the
affected risks in the {{link:RISK-REGISTER}} in the same PR.

## 3. Notification duties

The company is the **client's vendor**: in almost every regime the duty is
to tell the **client** (the data owner), quickly and in writing, so that
the client can meet its own duties to individuals and regulators. Clocks
start at **discovery** - when the incident is known, or would have been
known with reasonable diligence. The shortest applicable deadline wins,
and client contracts are often shorter than the law.

| Data or regime | Who we notify | Deadline | Basis |
|---|---|---|---|
| Health information (HIPAA) | The covered entity (our client), with each affected individual's identity and what was involved | Without unreasonable delay, **no later than 60 days** after discovery - or sooner if the business associate agreement says so | 45 CFR 164.410 |
| Student records (FERPA) | The school (our client) | As its contract requires; FERPA itself has no notification clock, but the school must record the disclosure, and a third party that improperly rediscloses may be barred from access for at least five years | 34 CFR 99.32, 99.33(e) |
| Personal data (state laws) | The client (data owner), who notifies individuals and regulators | "Immediately" or "without unreasonable delay" under most state laws; some set specific days | Breach-notification law of each affected individual's state |
| Card numbers ("cardholder" matters) | The client, for its acquirer and the card brands | Immediately; preserve evidence for a forensic investigator | PCI DSS 12.10; card-brand rules |
| Protected material (protective orders) | Client counsel, who notifies the producing party and, if required, the court | As the order requires - usually promptly | The protective order |
| Any client data | The client, under the services agreement | Contract terms (commonly 24-72 hours) | Client agreement |
| Ransomware, extortion, other crime | FBI (IC3) | As soon as practical | - |
| Tenant identity (ETSU accounts) | ETSU information security office | Promptly | ETSU policy |
| Platform issue | Microsoft support | When Microsoft action is needed | Microsoft terms |

**Rules (tabletop 2026-10-15):**

1. **Notify on time, supplement later.** Never wait for the full scope: send
   a preliminary notice within the shortest deadline that applies, then
   update it as facts are confirmed (F1).
2. **Each client hears only about its own data.** A notice to one client
   never describes another client's documents, matters or people - that
   would be a second disclosure (F3).
3. **Notices go to the client's counsel.** Requests to a court or opposing
   party (an extension, a clawback) are made by the client's counsel, not
   by us.

A notice states, as far as known: what happened and when, when it was
discovered, what data and which individuals or matters are affected, what
has been done, and a contact.

## 4. Evidence handling

We are a forensics company; our own incidents get the same care as client
evidence:

- Export the relevant logs (Activity Log, resource logs, pipeline runs) as
  files, record each file's **SHA-256**, and store them in the write-once
  evidence storage with the incident record.
- The **incident record** is a Markdown file added by pull request under
  `compliance/incidents/` (date, severity, timeline, decisions with reasons,
  notifications sent and when, evidence hashes, lessons learned). It holds
  **no personal data** - affected individuals are counted, not named.
- Nothing that might be evidence is deleted until the incident is closed
  and any legal hold related to it is released.

## 5. Testing

A tabletop exercise every year, and after a major change to the business
or platform: a realistic scenario walked through step by step, recorded as
a pull request under `compliance/incidents/` (marked as an exercise), with
the gaps it finds turned into PRs or catalog gaps. First exercise:
2026-10-15, "Wrong matter" (`compliance/incidents/2026-10-15-tabletop-wrong-matter.md`):
eight findings, four fixed in this plan and four made stage 07 requirements.

**Incidents:** IR-2026-001 (2026-10-21, SEV3, not a breach): an ETSU tenant
administrator granted itself Owner through PIM and changed the prod SQL
server's admin and firewall outside change control; closed 2026-10-22
(`compliance/incidents/2026-10-21-unrecorded-privileged-access.md`).
Next: by 2027-10-15 (suggested scenario: ransomware, risk R-26).
