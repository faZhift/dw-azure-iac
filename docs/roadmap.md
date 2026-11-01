# Roadmap

Each stage lands as its own pull request (PR), goes through the PR dry
run, and deploys dev → test → prod on merge. Resource names are proposed
and approved before any stage is committed.

| Stage | Scope | Status |
|---|---|---|
| 00–02 | Foundations: tooling, CI/CD (Continuous Integration / Continuous Deployment) pipeline on a self-hosted agent, remote state bootstrap, one resource group per environment | ✅ deployed |
| 03 | Networking: DMZ (Demilitarized Zone) and internal VNets (Virtual Networks), app/data subnets, tiered NSGs (Network Security Groups) | ✅ deployed |
| 04 | Secrets and monitoring: Key Vault, Log Analytics, NSG rule logs, VNet flow logs + Traffic Analytics | ✅ deployed |
| 04b | Move all environments from North Central US to West US; Terraform state replicated to three regions | ✅ deployed |
| 04c | Diagnostics baseline: audit-level logs from every resource to Log Analytics, subscription Activity Log to a platform workspace, retention and daily caps per environment | ✅ deployed |
| 04d | Terraform state access by identity instead of shared key: `use_azuread_auth` on every backend, "Storage Blob Data Contributor" for the deployer, then disable shared-key access on the state accounts - so state writes are logged with *who*, not just *where* | ✅ deployed |
| 05 | Data: Azure SQL Database per environment (free offer in dev/test, Basic with geo-redundant backups in prod), Entra-only sign-in, SQL firewall + service endpoint, connection string in Key Vault, auditing to Log Analytics | ✅ deployed |
| 06 | Disaster Recovery (DR): backup-and-restore copy of prod in another allowed region via geo-restore, a DNS alias so prod's database address survives a failover, and DR drills toggled by PR | ✅ done (06a, 06r, 06b, 06c; first full drill passed 2026-09-28) |
| 07 | Compute / app: DW Security Services' mock review platform (App Service, a container and a key per matter, legal holds as code); outbound access by service-tag rules, no NAT gateway | designed (2026-10-17): [design](design-stage-07-review-platform.md), [ADR-0014](adr/0014-matters-as-containers-holds-as-code.md), PRs 07-1 to 07-10 |
| 08 | **Pipeline agents off the owner's PC**: Managed DevOps Pools (Azure VMs that exist only while a job runs), one per region; the pipeline's own managed identity with least privilege; owner access just-in-time through PIM | ✅ done 2026-10-14 (08f last) |
| C | **Compliance program** (decided 2026-09-28): audit-ready evidence for ISO/IEC 27001 (+27017/27018/27701), CIS Azure, NIST CSF 2.0, 800-53, 800-171, SOC 2, PCI DSS, HIPAA, FERPA, MCSB - see `compliance/README.md` | in progress (C1–C5 ✅; Key Vault recreation with 90-day retention (PRs 3c and 3d, done); write-once archives, evidence and long-term backups Locked (PR 2c, done); remaining: change management) |

---

## Subscription constraints that shape every stage

Checked 2026-09-25 against the live subscription:

- **Allowed regions.** An Azure Policy assignment on the Azure for
  Students subscription, "Allowed resource deployment regions", **denies**
  creating resources anywhere except: `northcentralus`, `westus`,
  `canadacentral`, `swedencentral`, `denmarkeast` (plus resources whose
  location is `global`, like Azure Front Door and Traffic Manager).
  **Set by Microsoft, not ETSU:** the assignment (`sys.regionrestriction`)
  was created by a Microsoft first-party provisioning app
  ("CABProvisioning", owned by Microsoft's own tenant) on 2026-09-21, the
  moment the subscription was created. It's part of the Azure for
  Students offer - don't try to remove it, even though subscription
  Owner technically has permission to delete policy assignments.
- **Azure SQL Database is restricted in North Central US.** Azure's SQL
  capabilities check for this subscription reports *"Provisioning is
  restricted in this region"* for North Central US, while `westus`,
  `canadacentral`, `swedencentral` and `denmarkeast` all report available.
  SQL Managed Instance is not restricted there, but costs far more.
  **Also Microsoft's, not ETSU's:** it comes from the SQL service itself,
  per subscription and region, not from any policy in the tenant.
  Microsoft doesn't publish per-subscription reasons - its docs only say
  "some subscriptions have limits to where they can create resources" -
  but in practice it's capacity management: credit-based offers
  (students, trials, sponsorships) get held back from regions where
  capacity is tight. Only Microsoft can lift it, via a **Region access**
  quota request (stage 05, option A), which Azure for Students isn't
  eligible for; ETSU's IT can't.

---

## 04b — Move to West US, and state in three regions

Decided 2026-09-25, after Azure SQL Database turned out to be
unavailable in North Central US for this subscription (see stage 05).

- **Bootstrap (done):** `NetworkWatcher_westus` in
  `rg-iaclab-networkwatcher-wus`; Terraform state replicated from North
  Central US to `stiaclabtfstatewus` (West US) and `stiaclabtfstatecnc`
  (Canada Central) with object replication; the bootstrap's own state
  moved into the replicated container.
- **Environments:** every name `-ncus` → `-wus`, `location = "westus"`.
  Each environment's plan is 24 to add, 24 to destroy - every resource is
  replaced, since a new name or region forces it. No data exists yet, so
  nothing is lost.
- **Resource groups may now be deleted while Azure-created Traffic
  Analytics resources (`NWTA-...`) are still in them** - otherwise every
  destroy would fail partway.

---

## 05 — Data

**As built (deployed 2026-09-26, build 42)** - see `terraform/modules/database/README.md`:

| | dev and test | prod |
|---|---|---|
| Server | `sql-iaclab-<env>-wus`, Entra-only (admin label `sqladmin-iaclab`), TLS 1.2 | same |
| Database | `sqldb-iaclab-<env>` (renamed from `...-<env>-wus` in stage 06a - no region, so a restored copy keeps the same name), **free offer** (serverless, 0.5-1 vCore, pauses after 60 idle minutes (Azure allows no other value here), pauses instead of billing when the allowance runs out), created with the `azapi` provider | `sqldb-iaclab-prod-wus`, **Basic**, 2 GB, **geo-redundant backups**, 7 days |
| Network | SQL firewall: `allow-admin-pc` (the owner's IP from the Library secret `ADMIN_IP_ADDRESS`, `none` = no rule - stage 08c; it was looked up each plan until then) and `allow-subnet-app` (service endpoint) | same **until stage 07**, when prod gets a private endpoint |
| Other | `sql-connection-string` in Key Vault (no password), auditing to Log Analytics | same |
| Cost | $0 | about $5/month |

Changes from the design notes below, all decided 2026-09-25/26:

- **Private endpoint deferred to stage 07** for prod: it only carries the
  app's traffic, and there's no app yet - about $8/month for nothing.
  Planned names: `pe-sql-iaclab-prod-wus`, `nic-pe-sql-iaclab-prod-wus`,
  `psc-sql-iaclab-prod-wus`, zone `privatelink.database.windows.net`,
  link `link-vnet-iaclab-internal-prod-wus`.
- **Free offer for dev and test, Basic for prod.** The free offer's
  backups are locally redundant only, so only prod can be geo-restored;
  dev and test are rebuilt from code instead.
- **Key Vault stays public** (RBAC still required on every request).
- **In-database users** (`CREATE USER ... FROM EXTERNAL PROVIDER`) come
  with the app's managed identity in stage 07.
- **Diagnostics completed afterwards (PR #21, build 44):** each database
  sends `Errors` and `Deadlocks`; `master` adds `DevOpsOperationsAudit`
  (Microsoft support engineers' actions); both VNets send
  `VMProtectionAlerts` (missed since stage 03). The databases' own audit
  events already arrive through `master` (verified), so they aren't sent
  twice.
- **Deploy history:** build 40 failed in dev (the free offer rejects any
  idle wait but 60 minutes - see `docs/01-cicd-setup.md`, "an Apply fails
  partway through"); PR #18 fixed it and build 42 deployed all three
  environments.

### Design notes (2026-09-25)

- **Azure SQL Database**, chosen 2026-09-25 over SQL Managed Instance: no
  instance-level features (Agent jobs, linked servers) are needed, it
  costs a fraction as much, and geo-restore only needs a free, instantly
  created logical server in the DR region rather than a pre-existing
  instance. Serverless, using the free offer where it fits,
  reachable only through a **private endpoint** in `subnet-data` (a
  private IP address inside the VNet, so the database has no public
  exposure). Private endpoints cost roughly $7–8/month each, which makes
  this the first stage with a real spending decision.
- **Region: West US**, with everything else (decided 2026-09-25). The
  North Central US restriction left three options, and moving the whole
  project won:
  - **A. Ask Microsoft to lift the restriction** (Azure portal → Help +
    support → "Service and subscription limits (quotas)" → SQL Database →
    Region access). **Not available:** the portal blocks it with "Your
    subscription isn't eligible for a quota increase. To request a quota
    increase, first upgrade to a Pay-As-You-Go subscription." The
    Support REST API can't file it either - it only offers the DTUs and
    Servers subtypes for SQL.
  - **B. Database alone in West US, everything else in North Central
    US.** Rejected: prod would depend on *two* regions being healthy
    (roughly doubling the ways it can go down) and every query would
    cross the country.
  - **C. Move every environment to West US** - chosen. Cheapest while
    there's no data yet; no split. See stage 04b.
- **Backups: geo-redundant, for geo-restore** (the chosen DR approach -
  see stage 06). Azure SQL keeps automatic backups and, with
  geo-redundant backup storage, copies them to the region's paired
  region. Costs a little more than locally redundant backup storage.
- Terraform writes each environment's connection string into that
  environment's Key Vault, so no connection string ever appears in code.
- The Key Vault may move behind a private endpoint in the same stage.

## 06 — Disaster Recovery

**Goal:** prove that prod could be rebuilt and serving in another region
if West US became unavailable, without ever interrupting
prod to test it. Comes directly after stage 05, because that's when
there's real data worth protecting.

### Phases

| Phase | Scope | Status |
|---|---|---|
| **06a** | **Pre-stage everything that costs nothing** in Canada Central (decided 2026-09-27): `environments/prod-dr` - prod's modules in `cnc` (`rg-iaclab-prod-cnc`, VNets 10.8/10.9, NSGs, `log-iaclab-prod-cnc`, flow logs + `stiaclabflowlogsprodcnc`, `kv-iaclab-prod-cnc`, `sql-iaclab-prod-cnc` with **no database**); `NetworkWatcher_canadacentral` via bootstrap; pipeline DR stages with their own approval, plus a `drOnly` run for a West US outage; database names made region-neutral (`sqldb-iaclab-<env>`) | ✅ deployed (build 46) |
| **06r** | **Region resilience** (decided 2026-09-27): any single region down must not break the architecture or the ability to change it. The one-per-subscription config split into `terraform/shared/{state,subscription,wus,cnc}`; the pipeline's **Detect Changes** stage runs only the chains a change touches, and every apply only when it has changes; every root's state location switchable (`TFSTATE_RG`/`TFSTATE_SA`); the admin-IP lookup falls back across three services, then the last known IP; break-glass runbooks in `docs/02-break-glass.md` | ✅ deployed (PR #26, build 53; apply-condition fix PR #28) |
| **06a test** | One real geo-restore of prod's database onto `sql-iaclab-prod-cnc`, then delete it. Needed because listing prod's geo-restorable backups fails with "subscription does not have the server" (SQL is restricted in East US, the paired region holding the geo-backups) | ✅ **passed** 2026-09-27 (build 57): restore took 48m42s; copy deleted by PR #29 (build 59; the delete took about 1 minute) |
| **06b** | **Geo-restore + DNS alias** (decided 2026-09-27, after the test passed) - see "A fixed database address: DNS alias" below. Built as `terraform/shared/sqlalias` (alias `sqlalias-iaclab-prod`, its own pipeline chain, a failover/failback switch via `azapi` actions); prod's and prod DR's `sql-connection-string` use the alias. Verified: DNS resolves through `sql-iaclab-prod-wus`, and a real Entra ID login through the alias works with full certificate checking | ✅ deployed (PR #31, build 62) |
| **06c** | **Drills, failover and failback** (decided 2026-09-27; runbook: `docs/03-dr-runbook.md`). `dr_mode` (`off`/`drill`/`failover`) in prod-dr, with the drill alias `sqlalias-iaclab-drill`; `failback_drill` (`off`/`georestore`/`copy`) in prod, building a temporary `sqldb-iaclab-prod-failback-drill`; failback through a database copy (planned) or geo-restore (Canada Central down); the DR copy's backups switched to **Geo** (the "Local" choice had been an untested assumption); post-apply login and DNS checks in the pipeline. **No schedule**: drills are run by PR when the owner decides. **First drill passed 2026-09-28** (PRs #34-#37): every path proven except moving the alias during a real outage | ✅ done |

### Geo-restore test result (2026-09-27)

- **It works.** PR #27 turned on the DR switch
  (`restore_prod_database_from_geo_backup` in
  `terraform/environments/prod-dr/main.tf`). Build 55 skipped the apply
  because of a pipeline condition bug (a bare `succeeded()` counts skipped
  stages as failures; fixed in PR #28). Build 57 then restored
  `sqldb-iaclab-prod` onto `sql-iaclab-prod-cnc` from prod's geo-backup.
- **Recovery Time Objective (RTO, how long you're down):** 48 minutes 42
  seconds for the restore itself (about 50 minutes from approval), for a
  nearly empty 2 GB Basic database. Expect it to grow with data size.
- **Recovery Point Objective (RPO, how much data you lose):** not
  measurable here (no data yet, and the API that reports the backup time
  fails). Microsoft documents geo-backups as up to about 1 hour behind.
- **The pre-check is unreliable:** listing recoverable databases
  (`recoverableDatabases`) still returns `SubscriptionDoesNotHaveServer`
  after the restore worked. Only a real restore (a drill) proves it.
- **Why East US's restriction doesn't matter:** the geo-backups sit in
  Microsoft-managed storage in the paired region, not in this
  subscription, and the restore reads them without contacting the West
  US server.
- **Decision:** 06b uses geo-restore + a DNS alias (about $0 extra, about
  1 hour RTO and RPO). A failover group (about +$5/month, seconds) stays
  the upgrade path if that becomes too slow.

Measured before deciding 06a: idle VNets, NSGs, Key Vaults, Log
Analytics workspaces, SQL servers (no database), flow logs and empty
storage accounts cost **$0.00**; only the always-free Microsoft Defender
plans are on, so a new server or vault adds no security-plan cost. Not
pre-staged: the database (about $5/month standing), private endpoints
and DNS zones, a second platform workspace (it would duplicate the
Activity Log), and anything compute.

**Pattern: backup and restore.** Nothing runs in the DR region between
drills. Data comes back via **geo-restore** from Azure SQL's
geo-redundant backups (chosen 2026-09-25 over a failover group, which
would keep a live replica and roughly double database cost). Everything
else is built from code at failover or drill time. The cheapest pattern
that still gives a real recovery path.

Expected numbers: RPO (Recovery Point Objective) around an hour, since
geo-replicated backups lag the live database; RTO (Recovery Time
Objective) in hours, dominated by the restore itself. The drill
measures the real values.

**Faster alternative, not chosen (prod went Basic with geo-redundant
backups in stage 05):** a **failover group** - a
continuously replicated secondary database in the DR region, one
connection address that follows the primary, RPO of seconds and failover
in seconds to a minute. Unlike geo-restore's backup copies, it works with
**any** region, paired or not. The catch is cost: the secondary is a full
database in the same service tier, and geo-replication disables
serverless auto-pause on both copies. A Basic-tier pair (a small fixed
size) is roughly $5/month per database - a cheap way to practice real
failover; a serverless General Purpose pair that can never pause is
roughly $100+/month per database. Possible split: geo-restore for dev and
test, failover group for prod.

**DR region: Canada Central (`canadacentral`).** It must differ from the
primary (West US) - an outage that takes out the database must not also
take out its recovery target. West US's official paired region, East US,
is **not in the subscription's allowed regions**; Canada Central is the
nearest allowed one. The trade-offs: Azure's staggered-update and
restore-priority guarantees only apply within a pair, and during a DR
event or drill the data leaves the US. There's no extra transfer charge
for crossing the border - Azure prices inter-region transfer by
continent, and US ↔ Canada is the same North America rate (roughly
$0.02/GB).

The whole DR environment (network, Key Vault, monitoring, later compute)
goes to Canada Central together, next to the restored database.

### A fixed database address: DNS alias (decided 2026-09-26)

Clients shouldn't need a new address after a failover. Azure SQL's
**DNS alias** gives a server a second name that can be re-pointed to
another server in **any** region - and Microsoft documents exactly this
use: after a geo-restore into another region, point the existing alias
at the new server and clients reconnect to the same name.

```
normal:    clients ──► <alias>.database.windows.net ──► sql-iaclab-prod-wus  (West US)
failover:  1. geo-restore prod's database onto the DR server           (Canada Central)
           2. re-point the alias to the DR server (up to 2 minutes)
           3. clients reconnect to the SAME name
```

- **Prod only.** An alias blocks serverless auto-pause, so none on the
  free-offer dev and test databases (prod is Basic, which never pauses).
- **Free**, and it fits geo-restore: nothing runs in the DR region until
  it's needed. A failover group's listener address would do the same
  job, but needs a live second database (see above).
- **It keeps the TLS certificate valid**: the alias ends in
  `.database.windows.net`, which Azure SQL's certificate covers. A
  custom domain name pointed at the server would fail the certificate
  check.
- **Prod's `sql-connection-string` switches to the alias**, so the app
  (stage 07) never has to change its connection string during a
  failover.
- **As built (06b):** `terraform/shared/sqlalias` - its own root and
  pipeline chain. `azapi_resource_action` calls create the alias (PUT)
  and move it ("acquire"; the failback is a `when = "destroy"` action),
  and never read it back, so planning contacts no region. See that
  folder's README. The notes below are the design reasoning.
- **Terraform can create an alias but not move it.** The move is a
  one-off failover command (`Set-AzSqlServerDnsAlias`, or the REST API
  "acquire" call). After a move, prod's Terraform would see the alias
  missing and try to recreate it - so the design has to keep the alias
  out of the way of prod's normal plans (for example, managed outside
  prod's state). Decided in the stage 06 plan.
- **Deleting a server deletes aliases that point at it** - one more reason
  a drill never re-points the real alias.
- **Unknown until tested:** whether the alias can be moved while West US
  is unreachable (the move is requested against the *new* server, but
  Microsoft doesn't say). The drill is where we find out, as far as a
  drill can without a real outage.
- **A drill never moves the real alias** - that would send real clients
  to the drill's copy. The drill creates its own **drill alias**, points
  it at the restored database, and tests through that; only a real
  failover moves the real one.

Alias names (global across Azure, like server names) are proposed in the
stage 06 plan - for example `sqlalias-iaclab-prod` and
`sqlalias-iaclab-drill`.

### Prerequisites

| Change | Status |
|---|---|
| Region is a variable: every name ends in `location_short`, set once per environment | ✅ done in stage 04b (`wus`; DR will use `cnc`) |
| Network Watcher name and resource group come from the region | ✅ done in stage 04b; stage 06 adds `NetworkWatcher_canadacentral` in `rg-iaclab-networkwatcher-cnc` (now in `terraform/shared/cnc`) |
| Terraform state survives a regional outage | ✅ done in stage 04b: primary in North Central US (a third region, separate from both prod and DR), replicated to West US and Canada Central. See `terraform/shared/state/README.md` |

### What gets built

- `terraform/environments/prod-dr/`: the same modules as prod (enforced since R2 part 2: Validate's `scripts/check-dr-parity.py` fails on any difference outside its `ALLOWED` list), with
  `location = "canadacentral"`, `location_short = "cnc"`, its own state file, and
  **non-overlapping address ranges** (e.g. `10.8.0.0/16` and up).
- It must be **self-contained**: no reference of any kind to West US
  resources (no remote state lookups, no data sources, no peering to
  primary VNets). Otherwise it can't be deployed at the one moment it's
  needed, when the primary region is unreachable.
- **Data layer:** geo-restore. Geo-restore can create the restored
  database in **any** region where a SQL server can be created, so the
  restore target just has to be one of the allowed regions.
- **The prod DNS alias**, on `sql-iaclab-prod-wus`, and prod's
  connection string switched to it (see above).
- **A failover runbook**: geo-restore, re-point the alias, check the
  app's connection - the real-outage version of the drill.
- **A `dr_test_mode` variable** that switches off real-world side effects
  (outbound emails, payments, partner APIs) and keeps scheduled jobs
  disabled, so a drill can never act on real customers. *(Not needed
  yet - there's no app. Moved to stage 07: `dr_mode = "drill"` should
  imply it.)*

### The DR drill: original plan (superseded)

> **Superseded by stage 06c (2026-09-27).** As built, a drill is **not** a
> separate or scheduled pipeline: it's a series of PRs flipping `dr_mode`
> and `failback_drill` (the owner's decision: no schedule), run through
> the normal pipeline, with automatic login/DNS checks after each apply.
> It also proves the way *back* (failback), which this plan didn't cover.
> The procedure and the results of each drill are in
> [03-dr-runbook.md](03-dr-runbook.md). The original sketch is kept below
> for the reasoning.

A separate pipeline, run on demand or monthly, that never touches prod:

```
deploy prod-dr (dr_test_mode = true)
  → geo-restore the latest geo-redundant backup into a NEW database
    in the DR region (prod's database is never touched)
  → point the DRILL alias (never the real one) at the restored database
  → run smoke tests through the drill alias, not via prod's addresses
  → record: time from start to serving (measured RTO - Recovery Time Objective)
            and replication lag (measured RPO - Recovery Point Objective)
  → remove the drill alias, terraform destroy
```

**Out of scope for now:** a global front door (Azure Front Door or
Traffic Manager) and a real planned failover. Both only make sense once
stage 07 gives prod something that serves requests.

## 07 — Compute / app

> **Designed and approved (owner, 2026-10-17):**
> [design-stage-07-review-platform.md](design-stage-07-review-platform.md)
> and [ADR-0014](adr/0014-matters-as-containers-holds-as-code.md). The
> decisions below, as made: the workload is **App Service** (B1 in prod,
> F1 in test, none in dev); the egress gap is closed by **service-tag
> rules** (the app reaches only SQL and Storage), no NAT gateway; prod's
> SQL private endpoint is built (decision D3); the app's identities are
> **user-assigned**, its database users created by SID; prod-dr gets a
> cold web tier and drill safety. The original notes follow.
>
> **Progress:** 07-1 design (#143, 2026-10-17) ✅ · 07-2 Node.js in the
> toolchain, agent image 1.0.2, `Microsoft.Web` endpoint on the agent
> subnets (#144, 2026-10-17) · synthetic matter data: six matters and
> dev's canary, 38 documents, each matter's data justifying the
> frameworks it brings into scope, a checker that refuses anything not
> provably synthetic (`app/review/data/`, #145) · 07-3 the keys-only
> vaults `kv-iaclab-keys-dev-wus` and `kv-iaclab-keys-prod-wus`
> (`terraform/modules/matter-keys`, #146) ✅ · 07-4 the four workload
> identities, in tier 0's regional roots (#147) ✅ · 07-4b their key roles
> and the pipeline's Managed Identity Operator on them alone, with an
> access check (#148) ✅ · the matter keys' one-year cryptoperiod in
> STD-CRYPTO, the compliance initiatives' rotation check set to it (#149)
> ✅ · 07-5 dev's matter account `stiaclabmatterdevwus` and the canary
> matter under legal hold (`terraform/modules/matter-storage`, #150) ✅ ·
> the pipeline's document-loading role `role-iaclab-matter-loader` (read
> and create only, `matter-*` containers and `documents/` only; tier 0,
> #151) ✅ · 07-6a the Matter Documents stage: the canary's documents
> loaded, Azure refusing an overwrite under its hold on every deploy, the
> nightly "Legal holds match the register" job, the register guard, and
> a register-only change running the West US chain (#152) ✅ · 07-6b the
> canary's legal hold released by a one-line register change (#153) ✅ ·
> 07-6c the canary disposed and crypto-shredded: lock lifted behind both
> manual verifications, container deleted, scope disabled, key deleted,
> and the nightly "Closed matters are gone" job (#154) ✅ · 07-6d the
> matter account's lock back on (#155) ✅ · 07-7a prod and prod-dr's app
> subnets ready for App Service (delegation, cross-region storage
> endpoint, storage NSG rules) and prod's SQL private endpoint (#156) ✅
> · 07-7b prod's matter account `stiaclabmatterprodwus` with the six
> matters, all under legal hold, and the Matter Documents (prod) stage
> (#157) ✅ · 07-8a the review apps' storage role `role-iaclab-review-app`
> (read, create only under `productions/`; tier 0, #158) ✅ · 07-8b the
> review app's core and its test environment: `terraform/modules/web`,
> `app-iaclab-review-test-wus` (F1), personas, the ethical wall and its
> test, read-only review, audit events, and the build, deploy and smoke
> steps (#159, #160) ✅ · 07-8c1 the app's Azure store: SQL sessions,
> coding and audit events in append-only ledger tables, documents from
> the matter account checked against their SHA-256; migrations, dev test
> matter `dw-2026-9002` and integration tests (#161) ✅ · 07-8c2 the
> production app `app-iaclab-review-prod-wus` (B1, VNet-integrated, its
> own identity, SQL through the alias and private endpoint), the apps'
> database users by SID with per-table grants, and prod deploys always
> behind the owner's approval, only when the app changed (#162) ✅ ·
> policy compliance back to 100%: the stage's new resources tagged or
> exempted with stated reasons, and a nightly check that every finding
> of our audit assignments is fixed or exempted (#163) ✅ · 07-8d1
> productions' prerequisites: request logs stored without cookie values
> (session IDs are secrets; risk R-36) and the app's storage role for the
> pipeline in dev, so integration tests prove production writes (#164) ✅ ·
> incident IR-2026-001: an ETSU administrator's portal changes to the prod
> SQL server reverted, its firewall rule removed, the security alert
> widened and a nightly SQL firewall check added (#165) ✅ · 07-8d2
> productions: Bates numbers, privilege log, the client's approval,
> expiring links with a separate access code, every download recorded in
> an append-only ledger (#166) ✅ · its dev database step's ledger check
> fixed (PIR-2026-005) (#167) ✅ · 07-8e the audit workspace: the
> compliance site of the same commit inside the app, and live evidence -
> the build's ethical-wall test, audit events, legal holds read from
> Azure next to the register, productions and their approvals (#168,
> done); 07-9a the cold DR web tier: `app-iaclab-review-prod-cnc`
> declared in prod-dr and created only in a drill or failover, reading
> the matter account's read-only secondary, productions paused in a
> failover, its own deploy behind the owner's approval and a DR-mode
> smoke test (#173, done); 07-9b the first app drill: prod's database
> geo-restored into Canada Central in 33m41s, the DR app reading
> documents and all six legal holds from the matter account's
> read-only secondary (#174; SQL's Redirect ports opened in #175,
> PIR-2026-006), switched off again, with the DR app's App Service
> authentication waiver extended to its resource group (#176, done);
> 07-10a deny guardrail G10, App Service apps and slots HTTPS only (#178,
> done); 07-10b the dev canary's destruction certificate DW-CERT-0001
> part 1 in the new register REG-DISPOSITION, with its deletion log
> records exported and hashed (`scripts/Export-DeletionRecords.ps1`),
> control MP-6, and every "Designed (stage 07)" status and risk measure
> brought up to what was built - and what was not; downloads recorded with
> the address App Service's front end appended, never a forged one (#179,
> done).
> **Stage 07 is complete.** Part 2 of the certificate (key purged) is due
> on or after 2027-01-17

- **Prod's SQL private endpoint** (deferred from stage 05, names above),
  and the in-database `CREATE USER` for the app's managed identity.
- A workload in `subnet-app`: a small VM (Virtual Machine), container, or
  App Service. Decided at the time.
- **The egress gap:** the NSGs deny all internet-bound traffic, so a VM
  couldn't even download updates. Options are a NAT (Network Address
  Translation) Gateway (roughly $30+/month) or tightly scoped outbound
  rules to specific Azure service tags.
- The app gets added to `prod-dr` and the DR drill, and the drill's smoke
  tests start exercising a real request path.
- **Drill safety for the app:** `dr_mode = "drill"` must switch off the
  app's real-world side effects (outbound email, scheduled jobs) in the
  Canada Central copy - the old `dr_test_mode` idea from stage 06.

## 08 — Pipeline agents: Managed DevOps Pools

Decided 2026-10-09 (owner): the pipeline must stop depending on the
owner's PC being on, and nothing may run (or cost) when no pipeline is
running. **Managed DevOps Pools** creates an Azure VM for each pipeline job
and deletes it afterwards; Microsoft runs the VMs, the subscription pays
per minute (about $5-8/month at today's volume, $0 idle).

Read-only checks (2026-10-09): the Azure DevOps organization is connected
to the ETSU Entra tenant and the owner is a Project Collection
Administrator; azurerm 4.81 has `azurerm_managed_devops_pool`; West US and
Canada Central both offer it. After registering the providers (PR #86) the
pool quota showed **only ARM64 families** (Dpsv5/Dplsv5/Dpldsv5, 5 vCPUs
each; every x86 family 0) - so agents are ARM64 and Microsoft's x86
"Azure Pipelines" images (tools preinstalled) are out.

| Decision (owner, 2026-10-09) | Choice |
|---|---|
| Operating system | Ubuntu 24.04 LTS, ARM64 (Canonical marketplace image, `latest`) |
| Agent size | `Standard_D2ps_v5` (2 vCPUs, 8 GiB, about $0.09/hour), 1 agent per pool |
| Regions | One pool per region (`wus`, `cnc`): a regional outage moves the pipeline to the other pool. The PC agent stays registered, switched off, as break-glass |
| Pipeline identity | Its own user-assigned managed identity per region, **least privilege**: Contributor + Resource Policy Contributor + Role Based Access Control Administrator with a condition that blocks granting Owner / User Access Administrator / Role Based Access Control Administrator, plus a small custom role for locks |
| Owner access | Stays permanent Owner (break-glass). Data roles (state, Key Vault secrets, evidence) become **PIM-eligible** (Entra ID P2 via the A5 student benefit): activated for up to 4 hours with a reason and MFA. SQL admin becomes the group `grp-iaclab-sql-admins`; the owner's membership stays standing (PIM for Groups needs a directory role and Graph permissions this tenant's sign-in can't provide - see 08g) |
| SQL firewall | `ADMIN_IP_ADDRESS` (Library secret in `vg-iaclab-contacts`) instead of detecting the agent's IP; **blank = no rule** (no standing network path) |

| Phase | Scope | Status |
|---|---|---|
| 08a | Pools, idle: per region `rg-iaclab-cicd-<r>`, `id-iaclab-pipeline-<r>`, `mdp-iaclab-cicd-<r>` (module `agent-pool`); one Dev Center + project in Canada Central (`dc-`/`dcp-iaclab-cicd-cnc`) for both pools - **Dev Center isn't offered in West US** (PR #87's West US apply failed on it, 2026-10-10; the Canada Central pool deployed and proved the ARM64 image); Dev Center and pool logs to the platform workspace | ✅ (PR #87; West US with #88) |
| 08b | **Tier 0** (owner, 2026-10-09): new root `terraform/shared/identity` holding the identities' permissions - Contributor, Resource Policy Contributor, custom `role-iaclab-pipeline-locks`, Role Based Access Control Administrator with a condition (only Storage Blob Data Contributor, never to a pipeline identity, for create AND delete), and the owner's exact data scopes (9 state containers, 2 evidence containers, 4 flow-log accounts, 4 Key Vaults). Its stages run only on the PC agent as the owner (separation of duties) | ✅ (PR #88) |
| 08c | "Who is who": `azurerm_client_config` stops meaning "the owner" in tier-1 code. Every SQL server's Entra admin becomes the group `grp-iaclab-sql-admins` (owner + both pipeline identities; defined in tier 0 with the `azuread` provider, PR #89, because tier 0 runs as the owner, who may create security groups); the SQL firewall's admin address comes from the Library secret `ADMIN_IP_ADDRESS` (`none` = no rule; the `external` IP lookup is gone); the tier-1 "whoever runs Terraform" role assignments leave tier-1 state (`removed`, `destroy = false`) and tier 0 adopts the owner's 19 (imports, nothing changes in Azure) | ✅ (PRs #89, #90) |
| 08d part A | **Portable pipeline**: every step with logic is PowerShell 7 (`pwsh:`) instead of cmd.exe or Windows PowerShell 5.1, so one YAML runs on the PC and on Linux. A failing `terraform`/`az` stops its step (`$PSNativeCommandUseErrorActionPreference`, replacing cmd's `\|\| exit /b 1`); the plan step lets only exit codes 0 and 2 through; the SQL-alias check asks Google's DNS-over-HTTPS instead of the Windows-only `Resolve-DnsName`. Everything still runs on the PC, so a green run proves the port alone. **Plus tier-0 hardening (owner, 2026-10-11, option A):** the pipeline identities trade Contributor for the custom `role-iaclab-pipeline-deployer` (Contributor minus writing managed identities and their federated credentials, attaching identities, Managed DevOps Pools and Dev Centers - so a hijacked run can't plant a backdoor sign-in or reconfigure its runners); the pools and identities move to new tier-0 roots `shared/cicd-wus` and `shared/cicd-cnc` (PC only; `removed` + `import`, nothing changes in Azure); the unused conditional role-granting right is removed (no tier-1 code grants roles since 08c) | ✅ (PR #91) |
| 08d part B | **The switch.** Every stage but tier 0 runs on the pools: the West US chain on West US's pool, Canada Central's on its own, region-less stages on West US's (Canada Central's on a DR-only run). Each job installs a pinned toolchain - Terraform, PowerShell 7 and uv by SHA-256 from `scripts/toolchain/versions.env`; the Azure CLI and Checkov from hash-locked requirement files (`--require-hashes`) - without sudo, then signs in as its pool's managed identity (`az login --identity`, `ARM_USE_MSI`). Break-glass run parameter "run every stage on the owner's PC". Every apply checks out its commit (a pool may give it a fresh VM). All 12 roots re-locked for windows_amd64, linux_amd64 and linux_arm64; the `external` provider removed. DR-drill SQL checks need the PC until 08f. When the PC is offline, tier 0 that is only being checked (nightly drift, pipeline-file changes) is skipped with a warning; a tier-0 code change still waits for the PC | ✅ (PRs #92, #93) |
| 08e | **Golden image** (owner, 2026-10-09; design 2026-10-12): bake the pinned toolchain into our own image, so agents boot ready (no install step) and every agent runs an image version that was built, scanned and approved. **Tier 0**: whoever publishes the image controls every agent, so Packer runs on the owner's PC, as the owner, in the post-merge deploy only (never a PR dry run). One Azure Compute Gallery per region (`gal_iaclab_cicd_wus` / `_cnc`), definition `img-iaclab-agent-ubuntu2404-arm64`; versions `1.0.x` from `scripts/toolchain/versions.env`, pools pinned to one version (rollback = a one-line PR). Rebuilt **monthly by PR** with security updates; **Trivy** fails the build on fixable critical vulnerabilities, and the software bill of materials (SBOM) and scan report go to evidence; CIS hardening later. Build VM `Standard_B2ps_v2` (the subscription's only ARM64 quota: Bpsv2, 10 vCPUs). PR 1 (#101): galleries, definitions, read access for Managed DevOps Pools; PR 2 (#102): the first image (`1.0.0`, images/agent), the tier-0 Build agent image stage, West US's copy, and both pools pinned to it; #103: build from the newest Ubuntu version Azure will deploy (its version list showed one still being published); #104: image `1.0.1` with a West US replica - Azure copies a version into another gallery only from a replica in that region - so West US makes its own copy. Live 2026-10-12: each pool runs `1.0.1` from its own region's gallery, and agents start with nothing to install | ✅ (PRs #101-#104) |

| 08f | **VNet injection and firewalls** (owner, 2026-10-12): each pool runs in its own region's VNet (`vnet-iaclab-cicd-wus` / `-cnc`, delegated `subnet-agents`, NSG, VNet flow logs), with service endpoints - free, where private endpoints would cost about $95/month - and default outbound access (no NAT gateway). Then every storage account, Key Vault and SQL server admits only the agent subnets, the owner's PC (`ADMIN_IP_ADDRESS`) and trusted Azure services. PRs: 1 (#105) the subnet-join role for the pool service, the pipeline's data access for the agent VNets' flow-log accounts (beside each region's Network Watcher, tier 1 - a tier-0 root would need the owner to hold a standing data role), and the cross-region storage endpoint feature (`AllowGlobalTagsForStorage`); 2 the VNets, subnets, NSGs and the pool service's roles (tier 0); 3 the pools onto their subnets, one deploy later so the roles have taken effect (the 08e pattern); 4 flow logs, the rules with the default still Allow, SQL VNet rules, drill checks on the pools, then a day of logs proving every caller is allowed; 5 Deny on Key Vaults, evidence and flow logs; 6 Deny on one state account as a canary (`stiaclabtfstatecnc`: whether object replication passes a firewall is undocumented); 7 Deny on the other two, and the compliance close-out. Known dependency: if Azure retires default outbound access, the agent subnets need a NAT gateway (about $37/month per region). PRs 1-4 live (#105-#108); the day of logs (2026-10-13, about 20 hours: deploys, dry runs, the nightly drift run, Publish Evidence, tier 0) showed every caller was an agent subnet, the owner's PC or a trusted service; PR 5 (#110, live 2026-10-14) added the auditor mechanism (`AUDITOR_IP_ADDRESSES`, evidence only) PRs 6 (#111) and 7: the state accounts one at a time - the canary proved object replication passes the firewall on Azure's trusted path | ✅ done 2026-10-14 |
| 08g | **Least-privilege data access** (owner, 2026-10-11). Tier-0 state belongs to tier 0: the pipeline identities' state role carries an Azure attribute-based access control condition refusing every blob operation (except listing names) on tier-0 state (`shared-identity.tfstate*`, `shared-cicd-*`); the owner's only standing data role is the custom `role-iaclab-tier0-state`, conditioned the other way (tier-0 state only). Everything else the owner had - Storage Blob Data Contributor on state, evidence and flow logs, Key Vault Secrets Officer - becomes **PIM-eligible** (Privileged Identity Management: activated for up to 4 hours with a reason and multi-factor authentication; the activation rules are Terraform too). All on resource groups, because the CanNotDelete locks on the accounts refuse deleting role assignments beneath them (PR #94's apply, deploy #20261011.12). Four pull requests: **A** adds everything (#96); **B** lifts the storage locks (#97); **C** (#98) removes the old container-scope and standing assignments; **D** (#99) restores the locks and adds an **Access checks** stage: on every run (dry runs, deploys, nightly drift) the pipeline identity proves its own limits - every copy of tier-0 state refused, a tier-1 state file readable (the control), and Azure's own effective-permissions answer showing no role-granting right and the deployer role's exclusions. The owner's `grp-iaclab-sql-admins` membership stays standing: PIM for Groups needs a directory role and Microsoft Graph permissions this tenant's sign-in can't provide | ✅ (PRs #94-#99; deploys #20261011.15, #20261011.19, #20261012.2) |

## S - The showcase

> **Designed and approved (owner, 2026-10-25):**
> [design-showcase.md](design-showcase.md) and
> [ADR-0015](adr/0015-a-public-showcase-with-private-writes.md). The
> production review app becomes the public showcase for potential
> employers: architecture, the full compliance site (public edition),
> operations and live posture, and the review platform itself. Anyone
> with the link; visitors' writes stay in a sandbox; people and
> organizations appear as roles; a nightly posture file in the
> write-once evidence accounts. Replaces the tabled public edition.

| PR | Contents | Status |
|---|---|---|
| S-1 | Design, ADR-0015, risks R-30 to R-33, control AC-22 (Planned) (#177) | done |
| (07-10) | Stage 07's last PRs: 07-10a guardrail G10, App Service HTTPS only (#178); 07-10b the dev canary's destruction certificate, MP-6, and every stale "Designed" status brought up to what was built (#179) | done |
| S-2 | The public edition of the compliance site: publication filter (`compliance/publication.psd1`), fail-closed leak check (`compliance/tools/Test-PublicEdition.ps1`), licensed titles dropped, private links as plain references; built and checked in Validate on every run (#180) | done |
| S-3a | The app's showcase mechanics: `SHOWCASE=on` (prod, prod-dr), the public edition packaged in the app, a sandbox for every session (the owner included), rate limits (120 requests / 40 POSTs a minute per address), noindex, the banner, smoke `--showcase` - still at the owner's address only (#181; proven on prod 2026-10-27: a visitor's coding stays in the session, and no write reaches `dbo.coding`) | done |
| S-3b | The Showcase front door with the Architecture and Operations pages (`docs/architecture.md`, `docs/operations.md`, three diagrams), every decision record and design rendered, the site's repository links fixed, the public edition at `/site/`; SYS-DESCRIPTION and SYS-DATA-FLOW as built (GAP-PL-DATAFLOW-ASBUILT closed, GAP-PL-MATTER-ISOLATION opened for the storage-layer residual) (#182) | done |
| S-4a | The `public-showcase` containers (both evidence accounts; write-once like all evidence), the evidence firewalls admitting each region's `subnet-app`, prod-dr's `AllowEvidenceStorageOutbound` (`Storage.CanadaCentral`) (#183) | done |
| S-4b | Tier 0 roles on `public-showcase`: Storage Blob Data Reader for the two review app identities, Storage Blob Data Contributor for the two pipeline identities (#184) | done |
| S-4c | Live posture: the nightly "Publish the public posture" job (every policy assignment, inherited ones disclosed), the public edition served from the evidence accounts and refreshed by every deploy (owner, 2026-10-27), layout C's navigation bar and posture strip on every page (owner, 2026-10-27); GEN-POLICY's compliant-resource counts corrected (#185); fixes (#186): the public upload's `$account:` parse error, now caught by a Validate check that parses every inline PowerShell step, and a 14-day `owner-count-measurement` exemption (Azure Resource Graph's security table empty since about 2026-10-27; owner 2026-10-28) | done |
| S-5 | Open the door: `public_access` on prod and prod-dr (owner, 2026-10-29; test stays private), `alert-iaclab-review-requests-prod-wus` (over 1,000 requests in 15 minutes), AC-22 Implemented, SC-5 with GAP-SC-WAF, R-30 to R-33 updated, STMT-REAL-SIMULATED, D2 superseded, "Closing the door" in `docs/operations.md` (#187; public since 2026-10-29, checked from outside the owner's address) | done |

## W - The wind-down

> **Designed and approved (owner, 2026-10-29):**
> [design-wind-down.md](design-wind-down.md) and
> [ADR-0016](adr/0016-wind-down-keep-the-showcase.md). The subscription
> is one $100 credit for 12 months, not $100 a month: $61.53 spent by
> 2026-10-28 at about $2.20 a day. The showcase stays up at the same
> address on the Free (F1) tier, with its final content in the package.
> Everything else that costs money goes, by pull request. The target is
> about $1 a month.

| PR | Contents | Status |
|---|---|---|
| W-1 | Stop the meter: the design, ADR-0016, the nightly schedule removed, `budget-iaclab-subscription` (the 12-month credit) and `budget-iaclab-monthly` at $5, CA-7 Partially implemented with GAP-CA-NIGHTLY, the "$100 a month" framing corrected (#188) | done |
| W-2 | Self-contained app: the frozen public edition (2026-10-30-build459-c30d20e, W-1's records) and posture (#20261029.5) bundled from the write-once evidence, checked against the manifest, pinned in `app/review/frozen.json`; "Final measurement ... as operated through 2026-10-29", never "stale"; the bar's "Live posture" becomes "Posture" (#189) | done |
| W-3 | Prod off the network: no `POSTURE_*`, no VNet integration, `STORE=memory` (the frozen showcase takes over); prod's smoke test without `--live-holds`; the system description and AC-22 as built (#190) | done |
| W-4 | Test destroyed: the root emptied (Apply Test deletes it all), its app's deploy stage gone; test out of 4 policy exemptions and the 2 cross-workspace alerts; the owner's just-in-time eligibility on its group removed (the pipeline's grants follow in W-5); CM-4, SA-11, AU-5, AU-6 and the system description as built (#191) | done |
| W-5 | Prod's plan B1 -> F1, the same app and address (in place; quotas measured at about 40 times its use); prod-dr keeps B1 until W-8 (DR parity allows it); the pipeline's grants on test's resources removed; SYS-DESCRIPTION, the BIA and R-30 as built (#192). Its apply was refused (PIR-2026-007): always-on off on B1 first (#193, with W-7), then the plan to F1 (#194) | done |
| W-T | **Teardown mode** (owner, 2026-10-31): no approvals, no build-validation dry runs, no lock verifications, no access checks; every job on the owner's PC agent (the cloud pools cost money per run); a site guard in every plan refuses to delete or replace the site, its identity, the state or the evidence it is built from (PROTECTED_NAMES); PR 194 also moves prod's plan to F1 | this change |
| BD-A | **Burn-down A** (owner, 2026-10-31: keep only the website): prod down to its resource group, plan and app (logs to the platform workspace, no agent rules); dev and prod-dr emptied; the SQL server forgotten until 2026-11-23; the four log-search alerts gone and the request spike a metric alert; the agent VNets' flow logs and every firewall subnet rule gone; the dev and prod-cnc exemptions gone; the pipeline's matter, app, database, integration and DR stages and the DR parity check gone; tier 0: every pipeline, matter and app grant, the owner's PIM eligibilities, and the workload identities other than the site's | this change |
| BD-B | **Burn-down B** (owner, 2026-10-31): both Managed DevOps Pools and everything under them (dev centers, galleries, agent VNets, pipeline identities); the owner's standing data roles narrowed to the state, evidence and archive groups; the site guard no longer protects the CI/CD group (the site's identity lives in rg-iaclab-prod-wus). Its run (#20261031.10) left prod and prod-dr unplanned: PIR-2026-009, fixed by PR 198 (Key Vault Administrator for the owner on the subscription until the teardown ends). The next run (#20261031.12): PIR-2026-010, fixed by PR 199 (the state accounts' agent-subnet rules and the image stage removed) | PR 197, PR 198, PR 199 |
| BD-D | **Burn-down D** (owner, 2026-11-01: "delete group 1 and 2"): the platform log workspace log-iaclab-platform-wus and its group, every diagnostic setting that fed it (the state, evidence and archive accounts' access logs, the app's logs, the subscription's Activity Log export), both Network Watchers and their groups, and Traffic Analytics' six leftover data collection rules and endpoints. The state accounts' locks are lifted for this one change (a lock refuses deleting the settings under it) and put back by the next PR (PR 201). Audit logging ends here; Azure keeps 90 days of Activity Log on its own. BD-C (the SQL server, after 2026-11-23) follows | PR 200, PR 201 |
| W-6 | Matter disposal: holds released (own PR), matters disposed, destruction certificates, per-matter keys erased, matter accounts and keys vaults destroyed | planned |
| W-7 | Prod's SQL database, private endpoint and private DNS (this change); the server and `shared/sqlalias` follow once the last Locked long-term backup expires (2026-11-23) - Azure refuses to delete a server holding one | in progress |
| W-8 | dev and prod-dr destroyed | planned |
| W-9 | Canada Central: `shared/cnc` except its Locked accounts, `shared/cicd-cnc`, the state copy | planned |
| W-10 | West US leftovers: flow logs, Network Watcher, the gallery (the pool on a Microsoft image), the alerts swapped, the extra workspace | planned |
| W-11 | The decommission record: a public page, final control statuses, the operations guide | planned |

## C - Compliance program

Decided 2026-09-28 (owner): **alignment with evidence** for every framework
above, within the budget (planned as $100 a month; it is one $100 credit for 12 months, ADR-0016), as if the system held education, health
and card data. Built into every change from now on: a PR that changes the
environment also updates its controls and documents; the pipeline refuses
unmapped resources. Budget-blocked controls are priced and documented with
what would be done. Separation of duties: accepted risk (one person).
Evidence reaches auditors as one private, time-limited link.

| Phase | Scope | Status |
|---|---|---|
| C1a | Catalog structure, first 51 controls (ISO 27001 / CSF 2.0 / 800-171 mappings), all documents as wireframes, completeness check, evidence site | ✅ done (PR #39) |
| C1b | Full control lists with NIST's official crosswalks to 800-53: ISO 27001:2022 (30 clauses + 93 Annex A), CSF 2.0 (106), 800-171 r3 (97), 800-53 r5.2.0 (1014). Downloads approved by the owner 2026-09-29; each source's SHA-256 recorded. Author-judgement mappings removed | ✅ done (PR #42, build 85) |
| C1c part 1 | HIPAA Security + Breach Notification (NIST's crosswalk, OLIR 110), MCSB v2 (Microsoft's own mappings), SOC 2 (61 criteria; AICPA's own 800-53 mapping, downloaded by the owner), PCI DSS v4.0.1 (all 280 requirements from the standard, owner-downloaded; two hops), FERPA (author-mapped). Downloads approved by the owner 2026-09-29 | ✅ done (PR #43, #44) |
| C1c part 2 | CIS Azure v2.0.0 (151, via Azure Policy), ISO/IEC 27017:2015 (121, from ITU-T X.1631 downloaded by the owner), ISO/IEC 27701:2019 (49, via the Privacy Framework); ISO/IEC 27018 recorded as a budget gap (no free edition) | ✅ done (PR #45, build 94) |
| C1d part 1 | Edition review 2026-09-30 of all 12 catalogs: 9 current; CIS Azure (v2.0.0 vs v6.0.0), ISO/IEC 27017 (2015 vs 2026) and 27701 (2019 vs 2025) superseded. Each catalog now records its edition, the newest, the evidence link and the review date; the check enforces a gap for every superseded edition and the owner's review interval (warn 365 days, 180 if superseded; fail at 730). New ISO editions are sold only (CHF 179-225 each): recorded as budget gaps, not bought (owner, 2026-09-30) | ✅ done (PR #46) |
| C1d part 2 | CIS catalog moved to Foundations v6.0.0 (127) + the in-use sections of the Database Services (Azure SQL Database, 8) and Storage Services (Blob + Storage Accounts, 30) benchmarks v2.0.0: 165 recommendations, owner-downloaded (free CIS account). Crosswalk through CIS Controls v8 safeguards and CIS's v8.1 to 800-53 mapping (both hops CIS's), every citation title-verified. Whole-Control citations get no hub (owner, 2026-09-30); missing resource locks recorded as GAP-CM-RESOURCE-LOCKS. Closes GAP-PL-CIS-V6. Compute Services PDF held in sources for future use | ✅ done (PR #47) |
| C2 | Built-in initiatives assigned audit-only via Terraform: 10 assignments `pa-iaclab-audit-*` in `shared/subscription`. First evaluation 2026-09-29: 15-65 non-compliant resources per framework, triaged in C4 | ✅ done (PR #41, build 83) |
| C3 part 1 | Evidence storage (owner's decisions 2026-10-04): module `evidence`, two copies uploaded separately (no replication: it conflicts with immutability) - `stiaclabevidencewus` / `stiaclabevidencecnc` in `rg-iaclab-evidence-wus` / `-cnc`, container `compliance-evidence`; 365-day version-level immutability (Unlocked); identity-only; CanNotDelete locks; StorageRead/Write/Delete to the platform workspace. Also fixed state-location examples left over from R1 (break-glass prod-dr init pointed at its frozen North Central US copy) First apply (build 120) left both accounts tainted: shared/wus and shared/cnc providers lacked `storage_use_azuread` and polled the key-less accounts with a key. PR #56 fixed the providers and replaced the empty accounts (build 122, verified in Azure: 365-day Unlocked immutability, keys off, lock, StorageRead/Write/Delete); PR #57 restores `prevent_destroy` | ✅ done (PRs #55, #56, #57) |
| R2 | **DR parity (owner, 2026-10-04): if the main region goes down, the DR region resumes with NO missing or damaged workflows.** Secrets: entered once in the Azure DevOps secret variable group `vg-iaclab-prod-secrets` (no Azure region), names + version numbers declared once in `terraform/environments/prod-secrets.json` (no values), read by prod and prod-dr; the pipeline writes each value write-only (`value_wo`: never in state) to `kv-iaclab-prod-wus` and `kv-iaclab-prod-cnc`; a check fails on a declared secret with no value and flags any undeclared secret found in a vault. Rotation = Library change + version bump by PR. Also a pipeline check that prod and prod-dr call the same modules with the same switches; stage 07 (compute/app) is built into both from its first PR. **Proven end to end 2026-10-06** (PR #60, build 148): a dummy secret entered once in the Library reached both vaults, with no value in either state file; it was then removed (PR #64)  Parity enforced: Validate runs `scripts/check-dr-parity.py` (fails on any prod/prod-dr difference outside its reviewed `ALLOWED` list) | ✅ done (secrets: PRs #58, #60, #64; parity check: PR #65) |
| Ops: state locks | A canceled dry run (build 136, 2026-10-05) left a stale lock on `shared-cnc.tfstate`, blocking the Canada Central chain; released by owner-approved break-glass `force-unlock` (2026-10-06). Fix: every plan/apply waits `-lock-timeout=15m` for a held lock (overlapping runs no longer fail), and manual runs can release a stale lock themselves (parameters `unlockRoot` + `unlockLockId`, GUID-checked, behind the production approval) - no PC command needed next time | ✅ done (PR #61) |
| C3 part 2 | Publish Evidence stage: after every deploy to main, `Export-PolicyResults.ps1` exports the 10 report-only assignments' results (non-compliant resources and policies by framework section) into new generated document GEN-POLICY (closes GAP-CA-POLICY-RESULTS), and the site is uploaded as `<date>-build<id>-<commit>/` to both evidence accounts (regions-down aware; one region failing = succeeded with issues). `scripts/New-AuditorLink.ps1`: read-only user-delegation link, max 7 days. Token-carrying links already existed (C1a) | ✅ done (PR #62) |
| C4a | Delete locks (CIS 9.3.9 / Storage 16.14; ReadOnly considered and rejected): CanNotDelete `lock-iaclab-cannotdelete` on the 3 state accounts and the prod and prod-dr flow-log accounts, switch `storage_delete_locks` per root. Owner's rule: removing a lock needs manual verification, at PR time (diff check, VerifyLockRemoval) and at deploy time (plan check, VerifyLockDeletion in every apply stage). Break-glass step 1 now lifts the replica's lock by CLI | ✅ done (PR #48) |
| R1 part 1 | **Resilience to any single region (owner, 2026-09-30).** State follows its failure domain: containers `tfstate-wus` / `tfstate-cnc` in all 3 state accounts, each home replicated to the other two (change feed on the West US and Canada Central accounts; StorageWrite added to their diagnostic settings, owner-approved). `regions-down.txt` declares an outage by PR so module/pipeline PRs pass without overriding branch policies. No state moves yet | ✅ done (PR #49) |
| R1 part 2 | Move the West US chain's state (shared/wus, dev, test, prod) to `tfstate-wus`: the merge run copies each state file if newer (serial/lineage checked), PR runs only read; the North Central US copies stay as frozen backups | ✅ done (PR #50) |
| R1 part 3 | Move the Canada Central chain's state (shared/cnc, prod-dr) to `tfstate-cnc`, same tested step (part 2 moved shared/wus, dev, test, prod in build 108: every plan "No changes", replicas in all 3 accounts) | ✅ done (PR #51) |
| R1 part 4 | Remove the one-time migration code (part 3 moved shared/cnc and prod-dr in build 111: every plan "No changes", replicas in all 3 accounts within 45 seconds); every root inits straight at its home; break-glass North Central US section becomes "a region is lost for good"; backend comments, state README and compliance texts describe the per-region homes | ✅ done (PR #52) |
| C4 | Technical gaps: drift detection, IaC scanning, 365-day log retention, alerting, classification tags, Key Vault hardening, flow-log shared keys | in progress: 365-day retention ✅ PR #66, nightly drift detection ✅ PR #67, IaC scanning (Checkov) ✅ PR #68, SQL long-term backups ✅ PR #71; alerting ✅ PRs #70 (daily-cap, security-change) and #76 (security-denials: log content); classification tags ✅ PR #77; flow-log shared keys off everywhere + deny guardrail G4 + purge protection on the prod vaults ✅ (2026-10-13; dev first in PR #74; the managed-identity route of PR #85 was abandoned once the agent VNet's key-less account showed Network Watcher writing without keys); Key Vault hardening ✅ (Deny firewall, stage 08f, 2026-10-14) | ✅ done |
| C5 | Organizational documents with the owner, for the fictional DW Security Services, LLC (eDiscovery): risk register as code (C5a), incident response plan and first tabletop (C5b), privacy, regulated data, retention and suppliers (C5c), acceptable use acknowledged | ✅ done (PRs #120-#123, 2026-10-15) |
| C6 | Change management governance (owner, 2026-10-17): change classes and emergency changes in PROC-CHANGE, a pull request template, REG-CHANGES-MANUAL for changes the pipeline can't make, REG-CHANGES-PIR (post-implementation reviews and change failure rate), change windows, CM-4 impact analyses | ✅ done (PR #136) |

## Backlog (not scheduled; each needs the owner's go-ahead)

| Item | Why | Notes |
|---|---|---|
| Nightly drift detection | A scheduled, read-only `terraform plan` of every root that flags any difference from the code - enforces "only Terraform changes things" before the portal is locked down. Built (owner, 2026-10-06): schedule 07:00 UTC, every chain planned, nothing applied; the Drift Report stage fails the run naming drifted roots and resources | ✅ done (PR #67) |
| A second pipeline agent (or a cloud-hosted fallback) | This PC is the only agent - the one piece that doesn't survive a single failure | Scheduled: stage 08 (Managed DevOps Pools, one per region) |
| Pipeline identity: a managed identity instead of the owner's `az login` | Future state; the owner stays owner/creator of everything for now | Scheduled: stage 08 (08b-08d) |
| Logic Apps (Consumption) | A possible future integration/automation layer | Discussed 2026-09-28, nothing decided: managed identity and HTTP actions keep it Terraform-only; OAuth-consent connectors wouldn't; SQL access would need a firewall rule for shared Logic Apps IPs |
| Flow-log storage accounts: shared keys off | Hardening | ✅ done (2026-10-13), enforced by guardrail G4 |
| Deny guardrails G5-G8 | Turn report-only checks that already pass everywhere into preventive controls | ✅ done (2026-10-14): storage firewall Deny + trusted-services bypass, Key Vault firewall + soft delete, Entra-only Log Analytics ingestion, resource region = resource group region |
| State replicas by pipeline copy (ADR-0013) | Object replication's change-feed polling cost about $60 a month (cost review, 2026-10-17) | ✅ done (2026-10-17, PRs #140 and #141): the pipeline copies state after every apply, a nightly hash check, the six policies deleted; change feed off, delete locks back on. All 18 state files matched across the three accounts after the deploy. The cost drop is confirmed from the storage metrics of 2026-10-18 onwards |
| Deny guardrail G9 | The last two report-only checks that offer Deny | ✅ done (2026-10-17, PRs #135 and #137): no expired storage account keys, no classic storage accounts. The first deploy failed on the initiative description's 512-character limit (PIR-2026-003) |
| Deny guardrails for App Service | Prevent the review apps from weakening: HTTPS only, minimum TLS 1.2, FTP off, remote debugging off | Done in stage 07-10a (this change): G10 denies apps and slots without HTTPS only, the one App Service check that offers Deny (owner, 2026-10-26: built-in only). TLS 1.2, FTP off and remote debugging off have only AuditIfNotExists checks, so the web module, Checkov and nightly drift detection enforce them. Exposure is never denied: the showcase opens the production app (ADR-0015) |
| Last Azure Policy gaps in CIS, SOC 2, NIST 800-53, HITRUST | Geo-redundant storage (GRS) on every storage account; every log category on SQL databases and Key Vaults (HITRUST diagnostic check); NetworkWatcher_northcentralus retired (untagged leftover) | ✅ done (2026-10-14); dev measured all SQL categories first (0.04 MB in 5 days) |
