# Design: the wind-down - the showcase on near-zero spend

> **Status: approved by the owner (2026-10-29):** the goal (section 1),
> the four decisions (section 3), the plan (sections 4 to 6) and the
> pull request order (section 7). Built by pull requests W-1 onward; decision
> record [ADR-0016](adr/0016-wind-down-keep-the-showcase.md).
> Nothing is changed before W-1 (owner, 2026-10-29: "change nothing
> tonight").

## 1. Goal

The subscription is Azure for Students: **one $100 credit for its 12
months**, with the spending limit on. When the credit runs out, Azure
disables the subscription and everything stops, the showcase included.
The program was planned as "$100 a month"; that was wrong, and this
design corrects it.

The owner's requirement (2026-10-29): **the public showcase stays up,
looking as it does now, at the same address, for the rest of the
subscription** (about 2026-09-25 to 2027-09-25). It must still show
everything that was accomplished. Most of the platform behind it can go.

## 2. The numbers (read-only, 2026-10-29)

- Spent through 2026-10-28: **$61.53**. Cost Management lags by about a
  day.
- Rate over the last 14 days: **about $2.20 a day**. At that rate the
  credit runs out around 2026-11-14.
- Left: **about $38**, for 11 months. Once the wind-down is done, the
  target is **about $1 a month, and never more than $2**.

The last 14 days ($33.54), by driver:

| Driver | 14 days | Removed by |
|---|---|---|
| Agent VMs (Managed DevOps Pools, D2ps v5, both regions) and their disks | $12.10 | the nightly schedule off (W-1); the Canada Central pool gone (W-9) |
| Terraform state accounts: container list and create operations on every run | $6.30 | fewer runs (W-1); fewer copies (W-9) |
| Matter storage: named encryption scopes, one per matter (prod and dev) | $4.40 | matter disposal (W-6) |
| App Service B1 (prod) | $3.70 | F1, free (W-5) |
| SQL Basic (prod), its private endpoint and private DNS | $4.80 | W-7 |
| Flow log storage, scheduled-query alerts (about $0.50 a month each), image snapshots, Key Vault operations | about $2 | W-9, W-10 |

## 3. Decisions (owner, 2026-10-29)

| # | Decision | Chosen |
|---|---|---|
| W1 | How the records read after the wind-down | **Both:** the public edition is frozen and labelled "As operated through" its date. The live register gives each retired control a new status, **Decommissioned**, with the dates it operated and its evidence kept. Nothing claims to be running when it isn't. |
| W2 | The pipeline afterwards | **Keep one pool, West US, with no schedule.** It runs only for pull requests. Every change is still a pull request through the pipeline (ADR-0001). The alternative, the self-hosted agent on the owner's PC, costs $0 but would admit the owner's address at the state firewall and undo stage 08. |
| W3 | Names | `budget-iaclab-subscription` for the 12-month credit. `alert-iaclab-review-requests-prod-wus` keeps its name and becomes a metric alert. |
| W4 | Cost claims in what the owner sends | No longer "under $100 a month": "on a $100 student credit, now about $1 a month". |

## 4. What stays, and what it costs

| Kept | Why | Cost a month |
|---|---|---|
| The prod review app `app-iaclab-review-prod-wus`, on its own plan scaled **B1 -> F1** | Same app, same address, same pages. Test already runs this package on F1 with `STORE=memory`, and the visitor sandbox is already in memory. | $0 |
| The final public edition and the final posture, **inside the app package** | The app reads no storage, so it needs no VNet integration (F1 has none). The build copies them from the write-once evidence account and checks each file against its manifest's SHA-256 first, so the package holds exactly the stored bytes. | $0 |
| The five Locked accounts: `stiaclabarchive{wus,cnc,ncus}`, `stiaclabevidence{wus,cnc}` | They **can't** be deleted until each blob's 365 days run out, which is after the subscription ends. Keeping them is the retention promise kept. About 1.2 GB in all. | about $0.10 |
| SQL long-term-retention backups (Locked: 12 monthly, 4 weekly) | They outlive the server by design. | cents |
| Governance: policy assignments and exemptions, Defender for Cloud's free tier, role assignments and PIM (Privileged Identity Management) | Free. They keep measuring what's left. | $0 |
| One Log Analytics workspace (West US) | The app's request log, and the locked accounts' logs. Within the 5 GB a month free. | $0 |
| `budget-iaclab-subscription` and `budget-iaclab-monthly` | Emails before the credit runs low (section 6). | $0 |
| `alert-iaclab-review-requests-prod-wus`, as a metric alert on the app's Requests | The public site still has a tripwire. | about $0.10 |
| The West US pool, its VNet, and the three state accounts | The pipeline, so changes still go through pull requests. No VM runs between jobs. | cents per pull request |

**F1's limits, which a visitor may notice:**
- The first visit after an idle spell takes a few seconds, because F1 has no Always On.
- The app gets 60 CPU-minutes a day. A crawler could stop the site until midnight UTC. That is also a free cost cap.
- The rate limits (120 requests and 40 POSTs a minute per address) are unchanged.

**Goes:**
- dev, test and prod-dr;
- prod's SQL, private endpoint, private DNS and `shared/sqlalias`;
- prod's VNet integration;
- matter storage and its keys (W-6);
- flow logs and Network Watcher;
- the Canada Central pool and both image galleries (the West US pool moves to a Microsoft image);
- the Canada Central workspaces;
- every scheduled-query alert.

## 5. Rules for every W pull request

- **Pre-flight first** (read-only), with the findings in the PR description. Check:
  - locks and `prevent_destroy`;
  - cross-root references: identity's `data_scopes`, resource-scoped policy exemptions, diagnostic settings that point at a workspace being removed;
  - each root's state;
  - the agent's path to every account it must still reach.
- **The plan says exactly what the PR names.** Every destroy is listed in the description, and the plan is read at each gate before the owner approves.
- **The records change with the change.** A control whose measure is removed moves to Decommissioned in the same PR, never later (decision W1).
- **Data under retention is never forced.** Locked accounts and Locked backups stay. Matters leave by their own lifecycle: hold released, disposed, a destruction certificate (W-6).
- **The showcase is checked after every deploy:** the smoke test, then a page-by-page look at prod from outside the owner's address.
- **Batch where the pre-flight allows, one pull request in flight.** Each run costs agent time.

## 6. Budgets

- **`budget-iaclab-subscription` (new):**
  - $100 a year (time grain Annually, from 2026-09-01);
  - emails at 70, 80, 90 and 95% actual spend.
  - The pre-flight confirms Azure for Students accepts the Annually time grain.
- **`budget-iaclab-monthly` (kept):** lowered from $100 to **$5 a month**, at 50, 80 and 90%. It's the run-rate tripwire: a regression shows within a month, not when the credit is gone. The owner confirms the amount in W-1's review.

## 7. Pull requests, in order

| PR | Contents |
|---|---|
| W-1 | **Stop the meter.** This design, ADR-0016 and the roadmap. Remove the nightly schedule: its scheduled-only jobs (drift report, replicas, holds, disposed matters, policy, SQL firewall, public posture) stay in the pipeline, dormant; every merge still plans the roots it touches. The two budgets. The controls whose nightly measure ends: CA-7 becomes Partially implemented with GAP-CA-NIGHTLY, and seven others and the risks and documents say "until 2026-10-29". The Decommissioned status moves to the first PR that retires a control outright, since none does here. The "$100 a month" framing corrected wherever it appears (13 places: the README, the ADR index, ADR-0004, the roadmap, the ISMS scope, roles, a control, the risks, the subscription root). |
| W-2 | **Self-contained app.** When no posture storage is configured, the app serves the bundled public edition and posture. The build copies the frozen snapshot from `stiaclabevidencewus`, checked against its manifest. "As operated through 2026-10-29" goes on the strip and on `/posture`. Prod is compared page by page with today's. As built: the pinned edition is W-1's (2026-10-30-build459-c30d20e), the last the running platform published, so the frozen records carry the corrected credit framing; the posture is the last nightly (#20261029.5). |
| W-3 | **Prod off the network.** Remove `POSTURE_*` and VNet integration from prod, and set `STORE=memory`. The app reaches nothing. |
| W-4 | **Test destroyed.** This frees the region's free Linux plan if only one is allowed (pre-flight). |
| W-5 | **Prod to F1.** The plan's SKU changes B1 -> F1, in place: same app, same address. It is separate from W-3 because Azure refuses F1 while VNet integration exists. |
| W-6 | **Matter disposal.** First release the (synthetic) legal holds, in their own PR, as the module requires. Then dispose of every matter, issue the destruction certificates, delete the per-matter keys (cryptographic erase), and destroy the matter accounts and the keys vaults. |
| W-7 | **Prod's SQL.** The server, the private endpoint, the private DNS zone and `shared/sqlalias`. The Locked long-term backups remain. |
| W-8 | **dev and prod-dr destroyed.** |
| W-9 | **Canada Central.** Everything in `shared/cnc` except the two Locked accounts, whose diagnostics are re-pointed to West US. `shared/cicd-cnc` (pool, gallery, VNet). The state copy goes only where the remaining agent can reach. |
| W-10 | **West US leftovers.** Flow logs and Network Watcher. The pool on a Microsoft image, and the gallery gone. Alerts swapped (section 4). The extra workspace gone. |
| W-11 | **The decommission record.** A public page and a register entry: what ran and from when to when, the pull request and run counts, the final posture, what was destroyed, what is retained and until when, and why (the budget). Final control statuses, the roadmap marked done, and `docs/operations.md` brought up to date. |

**Spend estimate:**
- The wind-down: about $8 to $12, mostly agent time.
- Then about $1 a month for 11 months, about $11.
- That makes about $82 to $86 of the $100. Every day before W-1 merges costs about $2.20.

## 8. Pre-flight questions still open

- Does Azure for Students accept a budget with the Annually time grain? (Monthly budgets work: `budget-iaclab-monthly` exists.)
- How many free (F1) Linux plans does West US allow per subscription? This decides whether W-4 must come before W-5. **Answered (W-4, 2026-10-31):** one per region per subscription - Azure refuses another with "This subscription has reached the limit of 1 Free Linux app service plan(s) it can create in this region". Test's holds West US's, so W-4 comes first.
- Does scaling to F1 keep the access restrictions, the managed identity, HTTPS-only and TLS 1.2? (Test's app shows most of it.)
- Can the SQL server be deleted while its long-term backups are Locked, with the backups surviving? **Answered (W-7, 2026-10-31):** no - since 2026-02-17 Azure blocks deleting a logical server until every immutable long-term backup is gone. Prod's immutable ones are two weeklies (expiring 2026-11-16 and 2026-11-23); the monthly of 2026-10-07 predates the lock. So W-7 deletes the database now (no new Locked backup extends the date) and a later PR deletes the server and the alias after 2026-11-23.
- Which keys protect what? The per-matter keys in `kv-iaclab-keys-prod-wus` (23) protect only the matter accounts. Confirm before the cryptographic erase.
- How does the state copy reach `stiaclabtfstatecnc` today, and what replaces it once the Canada Central pool is gone?
- What happens to evidence-firewall rules that name a destroyed subnet?
- DW-CERT-0001's part 2 waits for a nightly "Closed matters are gone" run to report the purged key (after 2027-01-17). With no schedule, W-6 needs another way to run that read-only check, for example on a pull request deploy.
