# Disaster Recovery (DR) runbook: drills, failover, failback

Every step here is a **pull request (PR)** that flips a switch in
Terraform, merged and applied by the pipeline with your approval. Nothing
is done by hand in the portal or CLI (command-line interface). For
region outages in general (state storage, Azure DevOps), see
[02-break-glass.md](02-break-glass.md).

## The switches

| Switch | File | Values | What it does |
|---|---|---|---|
| `dr_mode` | `terraform/environments/prod-dr/main.tf` | `"off"` / `"drill"` / `"failover"` | `drill` and `failover` geo-restore prod's database onto `sql-iaclab-prod-cnc` (Canada Central) as `sqldb-iaclab-prod`. `drill` also creates the drill alias `sqlalias-iaclab-drill`. Both also create the cold DR review app `app-iaclab-review-prod-cnc` (B1 plan `asp-iaclab-prod-cnc`, PR 07-9): documents from the matter account's read-only secondary, productions off, the mode's banner on every page. Back to `off` **deletes** the restored copy and the app. |
| `point_prod_alias_at_dr_server` | `terraform/shared/sqlalias/main.tf` | `false` / `true` | Where prod's fixed address `sqlalias-iaclab-prod.database.windows.net` points: West US (`false`) or Canada Central (`true`). **Never** `true` for a drill. |
| `failback_drill` | `terraform/environments/prod/main.tf` | `"off"` / `"georestore"` / `"copy"` | Builds a temporary `sqldb-iaclab-prod-failback-drill` on `sql-iaclab-prod-wus` from the Canada Central copy. Never touches `sqldb-iaclab-prod`. Back to `off` deletes it. |
| `copy_from_database_id` / `restore_from_recoverable_database_id` | `module "database"` in `terraform/environments/prod/main.tf` | an ID, or unset | **Real failback only.** Setting one **replaces prod's database** with data from Canada Central. |

**Automatic checks.** After each of these applies, the pipeline proves
the result works, not just that Terraform finished. The script is
`terraform/scripts/test-sql-login.ps1`: a Microsoft Entra ID login with
full certificate checking, one read-only query, and a check of which
server answered.

| Stage | Checks |
|---|---|
| Apply Prod DR | `drill`: login through `sqlalias-iaclab-drill`. `failover`: login to `sql-iaclab-prod-cnc` directly. |
| Apply Prod | failback drill on: login to `sqldb-iaclab-prod-failback-drill` |
| Apply Shared SQL Alias | DNS (Domain Name System): `sqlalias-iaclab-prod` resolves to the server the switch names |
| Deploy the review app (prod-dr) | `drill` / `failover` only (PR 07-9): the smoke test in that mode - banner, productions off (503), every reviewer opens a document, and every legal hold read from the matter account's secondary with the DR app's identity matches the register |

## Region independence

Every step works with **any single region** down:

- A West US outage never blocks `prod-dr` or `shared/sqlalias`. Neither
  reads West US to plan: the source of the restore is an ID string, and
  the alias uses actions that never read back.
- A Canada Central outage never blocks `prod`. The failback source IDs
  are strings too, and a geo-restore reads the backup copies in Canada
  East, not the Canada Central server.
- North Central US down doesn't block a failover: prod-dr's state lives
  in Canada Central and prod's in West US. The SQL alias's state is in
  North Central US, so only a simultaneous outage of North Central US
  and West US would stop the alias move
  ([02-break-glass.md](02-break-glass.md)).
- Application secrets never depend on one region: each is entered once in
  Azure DevOps and written to both prod vaults by the pipeline, so
  prod-dr's vault already holds every secret prod has before any outage
  (roadmap R2; [01-cicd-setup.md](01-cicd-setup.md), "Application
  secrets (prod)").
- A PR's changed folders decide which chains run. So a failover PR that
  touches only `prod-dr/` and `shared/sqlalias/` never plans West US.

## Drill (both regions up; costs a few cents)

A drill proves both directions: West US → Canada Central (failover) and
Canada Central → West US (failback), without touching real clients or
prod's database. Each database in it is Basic, about $0.007 an hour.

**Since stage 08f** the drill runs on the pools like any other deploy: each
region's SQL server admits its own region's agent subnet (Microsoft.Sql
service endpoints work within one region), and the drill's login checks run
in that region's chain - prod's on the West US pool, prod-dr's on Canada
Central's. Before 08f they needed the PC.

**Only if you use the break-glass parameter** ("run every stage on the
owner's PC agent" - both pools down, say), **activate your PIM data roles**
first (docs/02-break-glass.md, "Your data access: activate it first"):
Storage Blob Data Contributor on the state resource groups and on
`rg-iaclab-prod-cnc` / `rg-iaclab-prod-wus`, and Key Vault Secrets Officer
on the same two. Each step fits inside one 4-hour activation; the hour's
wait between steps may need a fresh one.

1. **PR: `dr_mode = "drill"`.** Approve **Apply Prod DR**. The
   geo-restore takes about 50 minutes (build 57: 48m42s). The check
   then logs in through `sqlalias-iaclab-drill`. Then approve **Deploy
   the review app (prod-dr)**: the DR app's smoke test runs with
   `--drill --live-holds`. Green = failover path proven, database and
   app.
2. **Wait at least an hour** after step 1 finishes. The Canada Central
   copy needs its first geo-backup (Geo backup storage, copied to Canada
   East) before it can be geo-restored anywhere.
3. **PR: `failback_drill = "georestore"`.** Approve **Apply Prod** (after
   dev and test, which have nothing to do). This geo-restores the Canada
   Central copy into West US as `sqldb-iaclab-prod-failback-drill`, and
   the check logs in to it. Green = the unplanned-failback path is
   proven: Canada East geo-backups work despite the region being outside
   the allowed list. If the apply fails because no geo-backup exists
   yet, wait longer and re-run the pipeline on `main` (**Run
   pipeline**): same commit, no new change.
4. *(Optional)* **PR: `failback_drill = "copy"`.** Replaces the drill
   database with a **database copy** of the live Canada Central copy:
   the planned-failback path.
   **Policy compliance dips during a drill, on purpose:** the drill copy
   keeps no long-term backups (a drill must not leave 12 months of prod's
   data behind), so "Long-term geo-redundant backup should be enabled"
   reports it non-compliant until `dr_mode` is `off` again (owner,
   2026-10-25: measured, not exempted - a real failover's copy has them).
5. **PR: `failback_drill = "off"` and `dr_mode = "off"`**, together.
   Both drill copies and the drill alias are deleted. Check in Azure:
   `sql-iaclab-prod-cnc` holds only `master`, and `sql-iaclab-prod-wus`
   holds only `master` and `sqldb-iaclab-prod`.

## Failover (West US is down)

1. **One PR, two switches, nothing else:**
   - `dr_mode = "failover"` (prod-dr)
   - `point_prod_alias_at_dr_server = true` (shared/sqlalias)

   The dry run plans only `shared/cnc`, `prod-dr` and `shared/sqlalias`.
2. **Merge; approve Apply Prod DR, Apply Shared SQL Alias, then Deploy
   the review app (prod-dr).** The alias moves in about 2 minutes; the
   restore takes about 50 minutes or more. The checks confirm the alias
   points at Canada Central and that the restored database accepts
   logins; the DR app's smoke test runs with `--failover --live-holds`.
   Review and coding continue at `app-iaclab-review-prod-cnc`;
   **productions are paused** (the documents are the read-only secondary)
   until West US returns.
3. **Expect data loss of up to about 1 hour** (geo-backups lag the live
   database).
4. **If the alias check fails** (untested: whether "acquire" works while
   the old server's region is down), clients can use
   `sql-iaclab-prod-cnc.database.windows.net` directly. For the app,
   change prod DR's `connection_address` to that name by PR.

## Failback, planned (West US is back, Canada Central is up)

Data written in Canada Central during the outage must come back first.
Only then may anything in Canada Central be switched off.

1. **Stop writes** to the Canada Central database (the app's maintenance
   mode, once stage 07 has an app). Otherwise anything written after the
   copy is lost.
2. **PR: in prod's `module "database"`, set
   `copy_from_database_id = local.dr_database_id`.** Prod's plan must
   say its database **will be replaced** (delete the stale West US
   database, then copy Canada Central's). Approve **Apply Prod** only
   if that's the only database change.
3. **PR: `point_prod_alias_at_dr_server = false`.** The alias check
   confirms it resolves to West US again.
4. **PR: `dr_mode = "off"`.** Deletes the Canada Central copy. **Leave
   `copy_from_database_id` set in prod.** It's only read when the
   database is created. Removing it would change how the database is
   created, which **replaces prod's database** (the plan would say so;
   reject it). Remove it only in a PR whose plan shows no change to
   `sqldb-iaclab-prod`.

## Failback, unplanned (Canada Central fails while prod runs there)

The Canada Central copy has **Geo** backups in Canada East, so it can
still be rebuilt in West US (data loss up to about 1 hour).

1. **PR: in prod's `module "database"`, set
   `restore_from_recoverable_database_id = local.dr_recoverable_database_id`.**
   Prod's plan must show its database being replaced. Approve.
2. **PR: `point_prod_alias_at_dr_server = false`.** If the move fails
   because Canada Central is unreachable, point prod's
   `connection_address` at `sql-iaclab-prod-wus.database.windows.net`
   by PR until it's back.
3. When Canada Central is back: **PR: `dr_mode = "off"`**, and the same
   rule about leaving the source ID set in prod.

## What's been proven, and when

Every drill so far ran with **both regions up**: a regional outage can't be
staged on demand. The ✅ rows prove the mechanics; the ⚠️ rows are the
parts only a real outage can confirm.

| Path | Proven? |
|---|---|
| Geo-restore West US → Canada Central | ✅ build 57 (2026-09-27): 48m42s; drill 1, build 69 (2026-09-28): 47m46s - both with West US up |
| Geo-restore while West US is down | ⚠️ can't be drilled. Low risk: it's Microsoft's documented recovery for a regional outage, and it reads the geo-backup copies in East US (West US's pair), not the West US server |
| Failover PR plans with West US unreachable | ⚠️ can't be drilled. By design: `prod-dr` and `shared/sqlalias` name West US resources only as ID strings; their `data` lookups read only Canada Central's Network Watcher, the signed-in identity and the admin's public IP address, so planning never calls West US |
| Login through prod's alias | ✅ 2026-09-27 (06b); the pipeline's DNS check since build 67 |
| Login through the drill alias (pipeline check) | ✅ drill 1, build 69 |
| Geo backups on a Canada Central database (stored in Canada East, outside the allowed regions) | ✅ drill 1, build 69: requested and current `Geo` |
| Geo-restore Canada Central → West US from those backups | ✅ drill 1, build 71: 4m36s, about 1h10m after the copy came online |
| Database copy Canada Central → West US | ✅ drill 1, build 73: 2m56s |
| Changing `create_mode` replaces a database (what a real failback relies on) | ✅ drill 1, build 73, on the drill database |
| Alias move while the old region is down | ⚠️ can't be drilled; only a real outage |
| DR review app reads the matter account's secondary (East US) | Yes - app drill 1, #20261025.18 (2026-10-25): every reviewer opened a document and 6 of 6 legal holds read from the secondary with the DR app's identity matched the register; after PR 175 opened SQL's Redirect ports (PIR-2026-006) |
| Geo-restore West US -> Canada Central with the app | Yes - app drill 1, #20261025.16: 33m41s; login through the drill alias |

**Drill history**

| Date | PRs / builds | Result |
|---|---|---|
| 2026-09-27/28 | #34/69, #35/71, #36/73, cleanup #37 | All steps passed. Restore times varied a lot (47m46s West US → Canada Central vs 4m36s the other way, both nearly empty); keep planning on about 50 minutes or more. |
