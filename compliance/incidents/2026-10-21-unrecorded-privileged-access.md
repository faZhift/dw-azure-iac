# Incident IR-2026-001, 2026-10-21: privileged access by a tenant administrator, outside change control

> **Real incident** (not an exercise), handled under PLAN-IR. No personal data here: the account is "ETSU account A"; its identifiers stay in the Activity Log.

| | |
|---|---|
| Discovered | 2026-10-22 04:20 UTC, by the assistant: Apply Prod's plan in deploy #20261022.2 (PR 164) wanted to change the prod SQL server's Entra admin back to the group, a change no PR had made |
| Happened | 2026-10-21 22:24-23:05 UTC (one session, about 40 minutes) |
| Severity | Opened as **SEV2** (suspected unauthorized access). Lowered to **SEV3** (contained, no client-data impact) once the database audit showed only reads of synthetic lab data |
| Status | **Closed 2026-10-22.** Contained ~04:35 UTC. PR 165 deployed (#20261022.4: only `allow-admin-pc` left on the prod SQL server), and the nightly job "SQL firewall rules are only Terraform's" passed in #20261022.7 |
| Risk | R-20 "Privileged access held outside the company": it happened. Re-scored in this PR |
| Handled by | System owner (decisions), assistant (investigation, changes by PR) |

## What happened

ETSU account A is an ETSU Office of Information Technology administration account. Its directory job title is "OIT Account". It is in 49 groups for ETSU's infrastructure teams (Exchange, servers, storage, SQL). It holds **User Access Administrator at the tenant root (`/`)**, granted by itself on 2026-02-12. That is what Entra's "elevate access" does for a Global Administrator. It signed in to the Azure portal with password, key-based authentication and MFA, from one address that is not the owner's.

| UTC (2026-10-21) | Action (Activity Log, SQL audit) |
|---|---|
| 22:24 | Granted itself **Reader** eligibility on the subscription (PIM, until 2027-10-21) |
| 22:29 | Activated Reader on the prod SQL server (8 hours) |
| 22:39 | Granted itself **Owner** eligibility on the subscription (PIM, until 2027-10-21) |
| 22:41 | Activated Owner on the subscription (8 hours, until 2026-10-22 06:41) |
| 22:43 | The portal's Query editor added firewall rule `QueryEditorClientIPAddress_1792622631325` (its address) to `sql-iaclab-prod-wus` |
| 22:45 | Made itself the server's **Entra admin**, replacing `grp-iaclab-sql-admins`. The pipeline lost its admin rights on the prod database |
| 22:45-22:48 | 12 `SELECT` batches in `sqldb-iaclab-prod`: object lists and `TOP (1000)` of `audit_events`, `coding`, both ledger views, `schema_migrations`, `sessions` and a 2026-09-26 test table. **No writes, users or grants** |
| 23:02 | Advisor opened (registration) |
| 23:05 | `listKeys` on `stiaclabflowlogscicdwus`, as the portal's storage blade does. Shared keys are off there, so the keys can't be used |

Nothing else by this account in the subscription's 30 days of Activity Log. Every other privileged write in that period traces to the owner's own tier-0 Terraform runs.

## Analysis and decisions

- **Data:** everything read is the lab's synthetic data: personas, synthetic matter and document IDs, coding of synthetic documents, and session **hashes** (which open nothing).
- **Breach determination (PLAN-IR 2.5): not a breach.** No real client or personal data exists on the platform (ISMS-SCOPE), and nothing was taken or changed. No notification duty applies.
- **Detection:** `alert-iaclab-security-changes` fired only on the activation's role assignment (22:29). PIM eligibility and activation requests, and SQL admin and firewall writes, were not covered. The nightly drift run would have reported the admin change. It could not see the firewall rule: a plan reads only the children Terraform manages.
- **Containment:**
  - The deploy's Apply Prod (approved by the owner 2026-10-22) restored the group as SQL admin.
  - The Owner activation expired at 06:41.
  - The PIM eligibilities were **left in place**: an account with User Access Administrator at the tenant root can grant them again at will, so removing them would contain nothing, and they belong to ETSU's administration.
- **Owner decision (2026-10-22): no report to ETSU's information security office**, on the assumption that ETSU's Office of Information Technology routinely audits student subscriptions (the tenant is ETSU's: Azure for Students). The residual risk is retained in R-20.

## Changes (this PR)

| Change | Where |
|---|---|
| The Query editor's firewall rule deleted, once (it is not Terraform's, so no plan would remove it) | `terraform/environments/prod/main.tf` (`azapi_resource_action.remove_query_editor_firewall_rule`) |
| The security alert also covers PIM eligibility requests, PIM activation and assignment requests, SQL Entra admin writes and SQL firewall rule writes | `terraform/shared/subscription/alerts.tf` |
| Nightly job "SQL firewall rules are only Terraform's": fails, naming server and rule (never an address), on any rule Terraform doesn't make | `scripts/generate-pipeline.py` (Drift Report) |
| R-20 re-scored: likelihood 3, as it happened | `compliance/risks.psd1` |

## Evidence

The originals are kept where nobody can alter them:
- the Activity Log, in workspace `log-iaclab-platform-wus` (365 days) and in the West US write-once archive;
- the prod database's audit (SQLSecurityAuditEvents), in `log-iaclab-prod-wus` (365 days) and in the same archive.

They were read with read-only queries on 2026-10-22: `AzureActivity` filtered on the account's object ID, and `AzureDiagnostics` (Category `SQLSecurityAuditEvents`) filtered on its principal name. **Not done:** the file exports with SHA-256 that PLAN-IR section 4 asks for. The archives' write-once copies stand in for them in this incident.

## Lessons learned

1. **Alert on each privileged step, not only the end result.** Granting oneself PIM eligibility and changing a database admin are as telling as a role assignment (fixed: alert).
2. **Drift detection has a blind spot for unmanaged children** (firewall rules here). Each such child needs its own nightly check (fixed: SQL firewalls). The same could apply to other children; they will be reviewed at the next quarterly access review.
3. **A change outside the pipeline broke the pipeline:** with the admin replaced, the next prod database migration would have failed. Nightly drift would have caught it, but only the next morning.
4. **For investigations, query `AzureActivity` in Log Analytics:** `az monitor activity-log list` returned nothing for windows longer than a few days here.
