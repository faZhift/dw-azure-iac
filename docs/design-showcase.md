# Design: the showcase - the platform, open to visitors

> **Status: approved by the owner (2026-10-25):** the four decisions in
> section 2, the names (section 11) and the pull request order
> (section 16). Built by pull requests S-1 to S-5; decision record
> [ADR-0015](adr/0015-a-public-showcase-with-private-writes.md).
>
> This design replaces the tabled public edition (local branch
> `public-edition-design`, 2026-10-16/17). What changed since: the
> compliance site already runs inside the review app (stage 07, decision
> D8), so the showcase needs **no new web app, plan or domain** - the
> production review app gains a public front door. What carries over:
> licensed framework text as IDs only, the "not affiliated" disclaimer,
> the names R-30 to R-33 and ADR-0015, and the GitHub mirror (still
> later, its own design).

## 1. Goal

DW Security Services is fictional; the platform, its controls and its
evidence are real. The owner built it to show architecture, governance,
risk and compliance (GRC) and engineering practice to potential
employers (owner, 2026-10-25). A visitor given one link must be able to
see, without an account and without the owner present:

1. **The architecture:** what runs where, why (the decision records),
   and how it fails over.
2. **Compliance adherence, in full:** every framework, control, document,
   gap, risk and accepted exception - the same compliance site an auditor
   uses - and Azure Policy's own measurement of it.
3. **Stability, measured:** last night's drift check, the policy
   results, the legal holds checked against Azure, test results, disaster
   recovery drills and their timings - each read from a record that
   can't be edited afterwards.
4. **Practice:** how a change is made (pull request, dry run, gates,
   post-implementation reviews), incidents and how they were handled.
5. **The review platform itself:** sign in as any persona and use it, on
   the real production data (synthetic), with the ethical wall enforced.

And none of it may weaken the platform: no visitor can change a record,
reach a document outside their persona's scope, or cost real money.

## 2. Decisions (owner, 2026-10-25)

| # | Decision | Chosen |
|---|---|---|
| S-D1 | Who can open the finished site | **Anyone with the link.** The production app is opened to the internet in the last pull request (S-5); the deployment endpoint (SCM, Kudu) stays agent-only. Rate limits in the app, a request-spike alert, `X-Robots-Tag: noindex` |
| S-D2 | What a visitor may do in the review workspaces | **Sandbox:** visitors read the live production data, but their coding decisions and productions live only in their own session and are gone when it ends. Nothing a visitor does reaches an append-only ledger table or a held container |
| S-D3 | How real people and organizations appear | **Roles, not names:** the public build rewrites them generically ("the hosting university's tenant", "a tenant administrator account outside this project"); no staff object IDs, no tenant or subscription IDs, no screenshots from the university. The repository keeps the full records |
| S-D4 | How fresh the live numbers are | **A nightly feed:** the nightly run writes a small posture file to the write-once evidence accounts; the app reads the newest |

## 3. Pre-flight results that shape the design (2026-10-25, read-only)

| Finding | Consequence |
|---|---|
| The app's access restrictions admit only the owner's address and the agent subnets (stage 07 decision D2): anyone else gets 403 | Opening the door is one Terraform change in the web module (`public_access`), made last, after everything below is live and reviewed at the owner's address |
| **No audit policy in our initiatives looks at App Service IP restrictions.** The 13 App Service checks that evaluate the prod app (HTTPS, TLS, FTP, remote debugging, HTTP version, CORS, logs, managed identity, VNet endpoint, runtime versions, location) are all compliant; "authentication should be enabled" is already exempt (`org-app-registrations`); "App Service apps should disable public network access" (1b5ef780) is in none of our assignments | Opening the door adds **no policy finding**. Checked again in S-5's pre-flight |
| The compliance site is already built per commit and served by the app to the auditor persona (`/audit/site/`) | The public build is a second edition of the same builder, not a new site |
| **22 files name ETSU**; one names the subscription ID; the incident record IR-2026-001 describes a university staff account; the evidence folder holds a university MFA screenshot | A **publication filter** (section 5): a reviewed replacement map plus a leak check that fails the build. The records themselves stay unchanged |
| The change log and evidence links point at the private Azure DevOps organization | Public pages show the PR number, title, date and commit without a link (until the GitHub mirror exists) |
| The app can't reach Azure Resource Manager: `subnet-app`'s network security group allows only SQL and Storage outbound | Live Azure numbers can't be fetched by the app; **the pipeline pushes them** (section 8). The internet-facing identity stays read-only on data, with no management-plane access at all |
| Publish Evidence runs only on deploys to main, never on the nightly run | The nightly run gets its own step that writes the posture file |
| Every page view already writes a metadata-only audit event to the append-only `audit_events` ledger table | Visitors' views are logged like everyone's (AU-2), with no address and no free text. Only free-text writes (coding notes) and productions go to the sandbox |
| Coding notes and productions are free text or files, and the ledger and held containers can never be cleaned | Sandboxed (S-D2): a stranger can't leave permanent content for the next visitor (risk R-33) |
| Prod's Log Analytics workspace has a **1.5 GB daily cap**; a flood of requests could fill it and stop ingestion for the day | Rate limits (section 7), the existing daily-cap alert, and the diagnostic setting's second copy to the write-once archive account, which has no cap |
| The production app is one B1 instance with no autoscale | Traffic cannot raise the compute bill; only outbound bandwidth (cents) grows |
| `AC-22` (Publicly accessible content) is in the NIST SP 800-53, 800-171, SOC 2 and ISO/IEC 27017 catalogs but in no control file | New control AC-22 (section 14) |
| Cost: $51 month to date on 2026-10-25, about $63 for the month | The showcase adds about $1 a month (section 15) |

## 4. What a visitor sees

```text
/                      Showcase home: what this is, the disclaimer, a guided tour,
                       today's posture in one line (with its snapshot name)
/architecture          diagrams (regions, networks, identity tiers, pipeline, DR),
                       the decision records, the stage designs
/compliance/...        the compliance site, public edition (section 5)
/operations            how a change is made, gates, drift detection, DR drills
                       and their results, incidents and post-implementation reviews
/posture               live posture: the newest nightly posture file, rendered,
                       with its snapshot name, time and SHA-256 (section 8)
/sign-in               the personas (reviewers, client attorney, case manager,
                       auditor), as today - every visitor session is a sandbox
/audit                 the auditor's workspace, as today
```

Every page carries the synthetic-data notice and the footer: "DW Security
Services, LLC is a fictional company, not affiliated with any real company
of a similar name. Its platform, controls and evidence are real."

## 5. The public build

`Build-ComplianceSite.ps1` gets an `-Edition Public` switch. The private
edition - the one stored in the evidence snapshots - stays exactly as it
is: it is the audit record.

- **Publication filter** (`compliance/publication.psd1`, reviewed by PR):
  - `Replace`: exact terms and their generic wording, applied to the
    rendered text (for example the university's name -> "the hosting
    university").
  - `Block`: patterns that must never appear in the output - GUIDs
    (tenant, subscription and object IDs), email addresses other than
    `.example` ones, IPv4 addresses other than documentation ranges,
    shared access signatures, anything under `compliance/sources/`.
  - `Omit`: files left out entirely (the university MFA screenshot).
  - The owner's admin address and the auditor addresses are checked
    from the Library secrets at build time, never written in the file.
- **Leak check, fail-closed** (`compliance/tools/Test-PublicEdition.ps1`):
  after the build, every output file is scanned whole (a name can break
  across lines) against `Block`, every GUID, every email address outside
  the example domains, every phone number outside 555-0100..0199, every
  public IPv4 address that is not a framework control ID (CIS `6.1.1.1`
  looks like one), and the exact values of the contacts group's secrets.
  One hit fails the build and names the file, line and rule - never the
  matched text. Each rule was proven in S-2 by planting a fake example of
  each in a copy of the build; one planted shared access signature was
  missed at first (HTML writes `&` as `&amp;`) and the rule fixed.
- **Runbook commands keep working as documentation:** a real
  organization in a `dev.azure.com` URL becomes `YOUR-ORG`.
- **Licensed text: IDs only.** Built in S-2, it turned out narrower than
  planned: the frameworks whose `License` says "IDs only, own wording"
  already carry the author's own short titles, which are published. Only
  CIS's titles are the publisher's text (CC BY-NC-SA 4.0), and a portfolio
  shown to employers should not have to argue "non-commercial", so the
  public edition drops them (`DropTitles`) and says so on the page.
- **Links:** repository paths become site pages where one exists (the
  decision records, runbooks and designs are rendered as pages), else
  plain text; Azure DevOps links become plain PR numbers and titles.
- **No access-token script** (the private edition's SAS link handling).
- **Architecture and Operations pages** are generated from the
  repository: `docs/adr/`, the stage designs, the DR runbook's "what's
  been proven" table, `compliance/incidents/`, REG-CHANGES-PIR. Diagrams
  are SVG files in `docs/diagrams/`, drawn by hand and reviewed by PR,
  with a check that every resource group they name exists in Terraform.

## 6. The visitor sandbox

- **Every session on the production app is a sandbox session while
  `SHOWCASE=on` - the owner's included** (owner, 2026-10-26). The real
  write path stays proven by dev's integration tests on every deploy
  (coding, productions and links against the real ledger tables), and
  the production ledger keeps what it holds. Rejected: real writes from
  the owner's address, which would put that address into an app setting
  and make a header a trust decision.
- **Reads are real:** documents from the matter account (SHA-256 checked),
  legal holds from Azure, the ledger's existing coding and productions,
  audit events.
- **Writes stay in memory:** a visitor's coding decisions and productions
  are kept in a sandbox tied to the session, shown back to that visitor
  layered over the real data, and discarded at sign-out or expiry. They
  are never shown to anyone else, never written to SQL or storage. A
  banner on every page says so (as built in S-3a, in place of a mark on
  each item).
- **Audit events stay real:** a sandbox write keeps its usual event name
  (`document.coded`, `production.built`, ...) with `detail: sandbox` in the
  real ledger - the action, persona and document ID, never the note's
  text (as built: no new event types for queries to learn).
- **Caps (S-3a, from the B1 plan's memory - 76% at peak, mostly the
  platform; the app 41 MB):** 2 MB a sandbox, then 429 "This sandbox is
  full"; 48 MB and 500 sandboxes in all, least recently used evicted
  first; notes at most 500 characters. The pool keys sandboxes by the
  SHA-256 of the session ID.
- **The receiving party:** a sandbox production's link and access code
  work only inside that visitor's sandbox.
- **Sessions:** as today (random ID, hashed in SQL, 8 hours at most);
  the sandbox dies with the session or a restart.

## 7. Abuse limits

- **Per-address rate limits in the app** (no web application firewall:
  Azure Front Door is about $35 a month, recorded as a budget gap), as
  built in S-3a: token buckets of 120 requests and 40 POSTs a minute per
  client address; over the limit -> 429 with `Retry-After`; `/health`
  exempt. Sized from prod's request log (7 days to 2026-10-26): the
  pipeline's smoke test peaks at 45 requests and 22 POSTs a minute, a
  person at 11. **Agents can't be exempted by address:** every request in
  that log came from a public address, the agents' included. Addresses
  are kept hashed, in memory, at most 10,000.
- **The client address** is the **last** `X-Forwarded-For` entry: App
  Service's front end keeps a client-supplied header and appends the real
  address, so the first entry is the client's choice (found in S-3's
  pre-flight; the downloads ledger used the first entry until PR 179).
  Nothing else sits in front of the app; adding Front Door later moves the
  trusted entry.
- **Request size limits** on every form (4 KB a body); no uploads at all.
- **`X-Robots-Tag: noindex, nofollow`** and a `robots.txt` that disallows
  everything but LinkedIn's crawler, for the preview card of a shared link
  (owner, 2026-11-22; the pages carry Open Graph title and description):
  the site is for people given the link.
- **A request-spike alert** (S-5): a Log Analytics query alert on the
  app's request log, emailing the owner.
- **Cost stays fixed:** one B1 instance, no autoscale; the workspace's
  daily cap bounds log ingestion.

## 8. The live posture feed

- **The nightly run** (schedule 07:00 UTC), after the Drift Report, runs a
  new job "Publish the public posture" (`PublicPosture`). It writes one
  JSON file to container `public-showcase` in **both** evidence accounts
  (`stiaclabevidencewus`, `stiaclabevidencecnc`), named
  `posture/<yyyy-MM-dd>-build<id>.json`, write-once for 365 days like
  every evidence blob. The accounts' locked, account-level immutability
  applies to every container in them, so nothing in `public-showcase` is
  ever overwritten: each run adds a new file and the app reads the newest
  (S-4 pre-flight, 2026-10-27). The public posture's history can't be
  edited after the fact.
- **Contents** (no names, IDs or addresses - the publication filter's
  `Block` check runs on the file before upload): the run's number and
  commit; per Azure Policy assignment, compliant, non-compliant and
  exempt counts - **every** assignment that applies to the subscription,
  ours (`pa-iaclab-*` and the Microsoft cloud security benchmark default)
  and the hosting tenant's inherited ones, reported separately; the drift
  verdict per Terraform root; each nightly job's result (legal holds,
  closed matters, SQL firewall, policy findings, state replicas); the
  review app's test counts; the last 30 nightly runs' results. Cost was
  dropped (the owner's layout, 2026-10-27, shows none), so the pipeline
  needs no Cost Management read.
- **The inherited policy** (2026-10-27: 1 assignment, 1 finding -
  "Configure Azure Activity logs to stream to specified Log Analytics
  workspace", assigned above this subscription): shown as inherited and
  outside our control, with the reason it isn't exempted
  (`terraform/shared/subscription/exemptions.tf`): exempting the
  organization's assignment isn't ours to do, and our own diagnostic
  setting already streams every Activity Log category for 365 days.
- **The app reads the newest file** with its own identity and a read-only
  role on `public-showcase` alone: the full snapshots in
  `compliance-evidence` carry the unfiltered names, so the app is never
  granted them.
- **Where it shows** (the owner's choice, layout C, 2026-10-27): a
  navigation bar (Home, Compliance, Architecture, Operations, Live
  posture, Review platform) and a posture strip (Azure Policy, drift,
  legal holds, the time of the check) on every `/site/` page and in the
  review platform; the home page's four cards in a two-by-two grid,
  Compliance first.
- **The page shows** the file's name, time and SHA-256, so a reader can
  ask the owner for the same record from the evidence account.
- **Stale or missing:** older than 36 hours -> the page says so in red
  and shows the last good file; it never invents a value.
- **As built (S-4c, 2026-10-27):** `compliance/tools/Export-PublicPosture.ps1`
  writes the file; `src/showcase.ts` reads it. Each deploy's public edition
  goes to `site/<snapshot>/` with a manifest, `site/<snapshot>.json`, holding
  every file's SHA-256 and uploaded last as the sign that the snapshot is
  complete; the app serves a snapshot only when every file matches. The
  history is the last 30 posture files themselves (no Azure DevOps API).
  The pre-flight found GEN-POLICY's *Compliant resources* column showing 1
  for every assignment since 2026-10-05 (the export counted states, not
  resources); fixed in both exports, with a dated correction on the page,
  as the snapshots before it are write-once.
- **The public edition, kept current the same way** (owner, 2026-10-27):
  the site is packaged with the app, so a docs- or compliance-only change
  wouldn't reach it until the app next deployed. Publish Evidence, which
  runs after every deploy, also uploads the public edition (built and
  leak-checked in Validate) to `public-showcase/site/<snapshot>/` in the
  evidence accounts (the private evidence's snapshot name), and the app serves
  the newest copy, with the packaged one as the fallback - through the same
  read role and firewall rule as the posture file. Rejected: redeploying
  the app on every docs change (your prod gate on almost every PR), or
  accepting a stale site.

## 9. Opening the door (S-5)

- `public_access = true` in prod and prod-dr: the access restrictions'
  default becomes Allow; the SCM site keeps its own Deny list (agents
  only); HTTPS only and TLS 1.2 stay.
- Test stays private: it is where every change is seen first.
- Before the switch, the owner reviews the whole showcase from the
  owner's address on the production app.
- The runbook gets "Close the door": one line back to `false`, for an
  incident or a cost surprise.

## 10. Disaster recovery

The DR app (`app-iaclab-review-prod-cnc`, created only in a drill or a
failover) runs the same package with the same settings, so a failover
keeps the showcase online from Canada Central with productions paused.
It reads the posture file from `stiaclabevidencecnc`, which needs a
`Storage.CanadaCentral` rule on prod-dr's `nsg-app` and its
`subnet-app` on that account's firewall (S-4).

## 11. Names (approved by the owner, 2026-10-25)

| What | Name |
|---|---|
| This design | `docs/design-showcase.md` |
| Decision record | `docs/adr/0015-a-public-showcase-with-private-writes.md` |
| Risks | R-30 public abuse or cost, R-31 information disclosure, R-32 confusion with a real company, R-33 visitor content |
| Control | AC-22 Publicly accessible content |
| Publication map | `compliance/publication.psd1` |
| Showcase container | `public-showcase` in `stiaclabevidencewus` and `stiaclabevidencecnc` (owner, 2026-10-27; was `public-posture` - it holds the public site too) |
| Posture blobs | `posture/<yyyy-MM-dd>-build<id>.json` (write-once 365 days) |
| Public site blobs | `site/<yyyy-MM-dd>-build<id>-<commit>/...` (write-once 365 days) |
| Pipeline role (tier 0) | Storage Blob Data Contributor on `public-showcase`: both pipeline identities |
| DR app subnet rule | `AllowEvidenceStorageOutbound` on prod-dr's `nsg-app-prod` (`rg-iaclab-prod-cnc`): `Storage.CanadaCentral`, 443, priority 130 |
| App role (tier 0) | Storage Blob Data Reader on `public-showcase` only: `id-iaclab-review-prod-wus` (West US), `id-iaclab-review-prod-cnc` (Canada Central) |
| Evidence account firewalls | plus prod's `subnet-app` (West US) and prod-dr's `subnet-app` (Canada Central) |
| Web module variable | `public_access` (bool; true only in prod and prod-dr) |
| App settings | `SHOWCASE=on`, `POSTURE_ACCOUNT`, `POSTURE_CONTAINER` |
| Nightly job | `PublicPosture`, "Publish the public posture" (after the Drift Report) |
| Alert (S-5) | `alert-iaclab-review-requests-prod-wus` |

## 12. Diagnostic settings

None new. The `public-showcase` container is covered by each evidence account's
existing blob diagnostic setting (reads, writes and deletes, to the
workspace and the archive). The alert rule (S-5) is listed for the
owner's approval in that PR if Azure offers it a log category.

## 13. Expected policy and Checkov findings

- **Policy:** none (section 3). Re-checked in S-4 (the new container and
  role) and S-5 (the open app), with the lesson of PIR-2026-006: each
  platform-service path is proven from the workload's own subnet.
- **Checkov:** the web module's access-restriction checks are re-run
  against `public_access = true` in S-5; any finding is fixed or
  suppressed with its reason in the code.

## 14. Governance

- **ADR-0015** "A public showcase with private writes".
- **New control AC-22** (Publicly accessible content), *Planned* until
  S-5: only the pipeline publishes; every publication passes the
  publication filter and its leak check; content is reviewed in the pull
  request that changes it (the owner is the designated reviewer); what
  may never be published is listed in `compliance/publication.psd1`.
- **New risks R-30 to R-33** in the risk register.
- **Stage 07-10's App Service deny guardrails must not deny public
  network access:** they deny weakening (HTTPS only, TLS 1.2, FTP off,
  remote debugging off), not exposure.
- **Stage 07 decision D2** (the app admits only the owner and the agents)
  is superseded for prod and prod-dr in S-5, and recorded so.
- **What is real and what is simulated** (STMT-REAL-SIMULATED) is updated in
  S-5 to say the platform is public.
- **SC-5** (denial-of-service protection) joins the catalog in S-5,
  partially implemented, with the web application firewall as a budget
  gap.

## 15. Cost

| Item | Monthly |
|---|---|
| Today's run rate | about $63 |
| Posture blobs (about 10 KB a night, two accounts, kept 365 days) | under $0.01 |
| Request-spike alert | about $0.50 to $1.50 (by evaluation frequency) |
| Outbound bandwidth | cents |
| **With the showcase** | **about $64** |

## 16. Pull request sequence (approved, 2026-10-25)

| PR | Contents | Gates |
|---|---|---|
| S-1 | This design, ADR-0015, risks R-30 to R-33, control AC-22 (Planned) | None |
| (07-10) | Stage 07's last PR: App Service deny guardrails (weakening only), the dev canary's destruction certificate - after its soft-delete ends (about 2026-10-26) | Shared Subscription |
| S-2 | The public build: publication filter and leak check, IDs-only licensed text, links; built and checked on every run in Validate | Build agent image (pipeline file), prod app (pipeline file) |
| S-3a | The app's showcase mechanics: `SHOWCASE=on` in prod and prod-dr, the public edition packaged in place of the private one, the visitor sandbox for every session, rate limits, `noindex`, the banner, smoke `--showcase` - still at the owner's address only | Build agent image (pipeline file), Prod, Prod DR, prod app |
| S-3b | The Showcase front door with the Architecture and Operations pages (decision records, designs, the DR runbook's proven table, incidents and post-implementation reviews rewritten generically, diagrams - folded in by the owner, 2026-10-26). As built: `docs/architecture.md` and `docs/operations.md` (three diagrams), every ADR and design rendered by the site builder, every repository link in the site rewritten to a page or a plain reference (12 were broken), the public edition at `/site/`, SYS-DESCRIPTION and SYS-DATA-FLOW as built | Prod app |
| S-4a | The `public-showcase` containers, the evidence firewalls admitting each region's `subnet-app`, prod-dr's `AllowEvidenceStorageOutbound` | Shared West US, Shared Canada Central, Prod DR |
| S-4b | Tier 0 roles on `public-showcase`: the apps' Reader, the pipeline identities' Contributor. After S-4a: tier 0 and Shared West US apply in parallel, and a role on a container that doesn't exist yet fails at apply | Shared Identity (tier 0) |
| S-4c | The nightly `PublicPosture` job, Publish Evidence uploading the public edition, the app serving both (packaged copy as the fallback), layout C's navigation bar and posture strip | Build agent image (pipeline file), prod app |
| S-5 | Open the door (prod and prod-dr), the request-spike alert, AC-22 Implemented, SC-5, STMT-REAL-SIMULATED, D2 superseded | Shared Subscription (the alert), Prod (prod-dr's app exists only in a drill, so its plan has no change) |

## 17. Open points, settled in each pull request's pre-flight

1. ~~S-3: whether the owner's own sessions are real or sandboxed~~ -
   decided 2026-10-26: sandboxed (section 6).
2. ~~S-3: the forwarded-address header App Service sets that a client
   can't forge~~ - settled: the last `X-Forwarded-For` entry (section 7).
3. ~~S-3: sandbox and rate-limit numbers~~ - set in S-3a (sections 6, 7).
4. S-4: the pipeline identity's read of Cost Management for the
   month-to-date figure (its deployer role should allow it; checked
   first).
5. S-4: the evidence firewalls reference subnets in another root by
   their ID string (the module-output lesson from Checkov).
