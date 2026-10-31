# Operations

How the platform is run day to day: how a change is made and approved,
what is checked every night, how it recovers from losing a region, and
what went wrong and what was learned. Everything here is evidenced by
pipeline runs and records in the compliance site.

## How a change is made

One person holds every role (an accepted, compensated risk:
{{link:REG-RISK-ACCEPT}}), so the controls are in the process:

1. **A pull request** for every change, with a description of what changes,
   why, the pre-flight checks and the expected plan.
2. **An automated dry run** on the pull request: formatting, the IaC
   scanner (Checkov), the compliance catalog's completeness check, the
   public edition's leak check, the app's tests, and a Terraform plan of
   every root the change touches. Main is protected: nothing merges
   without a green dry run.
3. **Merging deploys.** Dev applies on its own (test did too, until it
   was destroyed in wind-down W-4); production, the
   recovery region, tier 0, the agent image and the production app each
   waited for the owner's recorded approval, and a lock lift for a second,
   manual verification, until the teardown (owner, 2026-10-31): since then
   nothing waits, every job runs on the owner's PC, and each plan's site
   guard refuses to delete what the public site needs.
4. **Proof after deploy:** smoke tests against the running app, then a
   write-once evidence snapshot in both regions.

Change classes, emergency changes and change windows: {{link:PROC-CHANGE}}.
Changes the pipeline can't make (Azure DevOps settings, the owner's
workstation) are recorded by hand in {{link:REG-CHANGES-MANUAL}}.

## Approval gates

| Gate | When it appears | Why a person approves |
|---|---|---|
| Apply Prod, Apply Prod DR | The plan of either changes something | Production and its recovery copy |
| Apply Shared (subscription, regions, state, SQL alias) | Their plan changes something | Policy, guardrails, alerts, shared networks and state |
| Tier 0 (identity, CI/CD roots) | Their code changed; runs on the owner's PC | Who may do what - the pipeline can't grant itself anything |
| Build agent image | The pipeline or image definition changed | Whoever builds the image controls every agent |
| Deploy the review app (prod, prod-dr) | The app or its pipeline changed | The running service |
| Manual verification | A change lifts a delete lock | A second, deliberate approval of a destruction |

## Every night

The scheduled run at 07:00 UTC applies nothing. It plans every root and
re-proves the controls; any failure emails the owner:

| Job | What it proves |
|---|---|
| Drift Report | Azure matches the code: a plan with changes means something was changed outside Terraform |
| Legal holds match the register | Every matter's hold in Azure is what the register says |
| Closed matters are gone | Every disposed matter's container, encryption scope and key are gone or disabled |
| SQL firewall rules are only Terraform's | No firewall rule was added by hand (added after incident IR-2026-001) |
| Our policy findings are fixed or exempted | Azure Policy: nothing non-compliant without a recorded, expiring exemption |
| State replicas match their home | The three copies of every Terraform state file are identical |
| Access checks | The pipeline identity still can't grant roles or read tier-0 state |

## Disaster recovery

<figure class="diagram">
<svg viewBox="0 0 1000 250" width="100%" role="img" aria-labelledby="dr-t dr-d" xmlns="http://www.w3.org/2000/svg">
<title id="dr-t">Recovering from the loss of West US</title><desc id="dr-d">Production runs in West US. Azure keeps geo-redundant backups of the database in East US. A failover pull request geo-restores the database into Canada Central, moves the database alias there and creates the recovery review app, which reads matter documents from the storage account's read-only secondary in East US and pauses productions. Proven in drills with both regions up: the database restored in 33 minutes 41 seconds in the app drill of 2026-10-25.</desc>
<style>.dg-box{fill:var(--card);stroke:var(--line);stroke-width:1.2}.dg-real{fill:var(--brand-tint,var(--card));stroke:var(--brand,var(--accent));stroke-width:2}.dg-ext{fill:var(--bg);stroke:var(--muted);stroke-width:1.2}.dg-t{font:12px system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--fg)}.dg-b{font-weight:600}.dg-a{stroke:var(--brand,var(--accent));stroke-width:1.8;fill:none}.dg-m{fill:var(--brand,var(--accent))}</style>
<defs><marker id="dr-arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path class="dg-m" d="M0,0 L10,5 L0,10 z"/></marker></defs>
<rect class="dg-box" x="10" y="30" width="250" height="90" rx="6"/>
<text class="dg-t dg-b" x="135" y="54" text-anchor="middle">West US (primary)</text>
<text class="dg-t" x="135" y="74" text-anchor="middle">prod database, review app,</text>
<text class="dg-t" x="135" y="90" text-anchor="middle">matter storage (RA-GRS)</text>
<rect class="dg-ext" x="375" y="30" width="250" height="90" rx="6"/>
<text class="dg-t dg-b" x="500" y="54" text-anchor="middle">East US (Azure's pair)</text>
<text class="dg-t" x="500" y="74" text-anchor="middle">database geo-backups;</text>
<text class="dg-t" x="500" y="90" text-anchor="middle">matter storage, read-only copy</text>
<rect class="dg-real" x="740" y="30" width="250" height="90" rx="6"/>
<text class="dg-t dg-b" x="865" y="54" text-anchor="middle">Canada Central (recovery)</text>
<text class="dg-t" x="865" y="74" text-anchor="middle">database geo-restored here;</text>
<text class="dg-t" x="865" y="90" text-anchor="middle">alias moved; recovery app</text>
<path class="dg-a" marker-end="url(#dr-arrow)" d="M260,75 L373,75"/>
<path class="dg-a" marker-end="url(#dr-arrow)" d="M625,75 L738,75"/>
<text class="dg-t" x="317" y="66" text-anchor="middle">continuous</text>
<text class="dg-t" x="682" y="66" text-anchor="middle">failover PR</text>
<text class="dg-t" x="500" y="160" text-anchor="middle"><tspan class="dg-b">Failover:</tspan> one pull request (dr_mode = "failover") restores the database, moves the alias,</text>
<text class="dg-t" x="500" y="180" text-anchor="middle">creates the recovery app and pauses productions (the matter copy is read-only); review continues.</text>
<text class="dg-t" x="500" y="210" text-anchor="middle"><tspan class="dg-b">Proven</tspan> with both regions up: geo-restore 48m42s and 47m46s (2026-09-27/28), 33m41s with the app (2026-10-25);</text>
<text class="dg-t" x="500" y="230" text-anchor="middle">the recovery app read every document and all six legal holds from the read-only copy.</text>
</svg>
</figure>

The runbook, every drill and what only a real outage can prove:
{{link:REF-DR-RUNBOOK}}. Recovery objectives and the business impact
analysis: {{link:PLAN-BCDR}}, {{link:REC-BIA}}. If Azure DevOps or a whole
region is unavailable: {{link:REF-BREAK-GLASS}}.

## When things went wrong

Failed changes are reviewed, not hidden: each post-implementation review
in {{link:REG-CHANGES-PIR}} gives what failed, the root cause, the fix and
what now prevents it. Six so far:

| Review | What failed | What prevents it now |
|---|---|---|
| PIR-2026-001 | A production apply, on the long-term backup policy | The policy's values written on every apply, never compared (a provider quirk) |
| PIR-2026-002 | Copying a state file after an apply (role propagation) | The copy retried; a failed copy is a warning, never a failed deploy |
| PIR-2026-003 | A policy initiative's description, over Azure's 512-character limit | A precondition: the plan fails, not the apply |
| PIR-2026-004 | The first app deploy, on its build ID | Named parameters and a guard in the deploy step |
| PIR-2026-005 | A database step, on its own ledger check | The check fixed and tested against a reproduction of every case |
| PIR-2026-006 | The recovery app's first drill: SQL's redirect ports were closed | Every platform-service path proven from the workload's own subnet |

**Incident IR-2026-001 (2026-10-21, severity 3, not a breach):** a tenant
administrator account outside this project granted itself access, changed
the production SQL server's firewall and administrator, and read synthetic
data. The next deploy's plan showed the change; Terraform restored the
administrator, a pull request removed the firewall rule, the security alert
was widened to these operations, and a nightly check failed on any
firewall rule Terraform didn't make (until the schedule ended, 2026-10-29). The response follows {{link:PLAN-IR}}.

## Closing the door

The public showcase is one setting: `public_access = true` on the web
module in `terraform/environments/prod/main.tf` and
`terraform/environments/prod-dr/main.tf`. For an incident, abuse or a cost
surprise (the request-spike alert, `alert-iaclab-review-requests-prod-wus`,
emails the owner above 1,000 requests in 15 minutes):

1. A pull request setting both to `false`, with the reason.
2. Its dry run shows one in-place change per app: the access restrictions'
   default back to Deny. Merge, and approve Apply Prod (and Apply Prod DR
   if its app exists).
3. The app then admits only the owner's address and the pipeline's agents,
   exactly as before the showcase opened; nothing else changes, and the
   evidence, the posture and the logs carry on.

Reopening is the same pull request with `true`.

## Evidence

- **Every deploy** publishes a write-once snapshot of the compliance site
  with that moment's Azure Policy results, in both regions, kept 365 days.
- **Destruction certificates** for disposed matters: {{link:REG-DISPOSITION}}.
- **Tests:** the ethical wall is tested against every persona and every
  matter on every build; the results are packaged with the app.
