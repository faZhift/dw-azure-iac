# modules/database

One Azure SQL logical server and one database per environment (stage
05). dev and test use Azure SQL's **free offer**; prod uses **Basic** with
**geo-redundant backups**, so it can be geo-restored into another region
(stage 06, Disaster Recovery).

| Resource | Name (dev shown) | Why |
|---|---|---|
| SQL logical server | `sql-iaclab-dev-wus` | The address you connect to (`sql-iaclab-dev-wus.database.windows.net`), and where logins, the firewall and auditing are configured. Free in itself. |
| Database | `sqldb-iaclab-dev` | The database. Free offer in dev and test, Basic in prod (table below). **No region in the name** - see below. None at all on the pre-staged Disaster Recovery server (`create_database = false`). |
| Firewall rule | `allow-admin-pc` | Admits the owner's public IP address from the Library secret `ADMIN_IP_ADDRESS` - **only while it's set**; `none` = no rule (stage 08c). |
| Virtual network rule | `allow-subnet-app` | Admits `subnet-app`, over its `Microsoft.Sql` service endpoint. |
| Key Vault secret | `sql-connection-string` | In the environment's vault. No password in it. The address is the server's own name, or for prod and prod DR the DNS alias `sqlalias-iaclab-prod.database.windows.net` (input `connection_address`; see `terraform/shared/sqlalias`). |
| Diagnostic setting (on `master`) | `diag-to-log-iaclab-dev-wus` | On the server's hidden `master` database: the audit log for **every** database on the server, plus Microsoft support's actions. See "Diagnostics" below. |
| Diagnostic setting (on the database) | `diag-to-log-iaclab-dev-wus` | The database's own errors and deadlocks. |
| Auditing policy | (server-level, no name) | Turns auditing on and points it at Azure Monitor (the `master` setting). |
| Microsoft support auditing policy | (server-level, no name) | Records what Microsoft support engineers do on the server, if they ever do. |

All three server names were checked as available before first deploy.
Like Key Vault names, they're global across **all of Azure**.

## Database names have no region in them

Servers are named per region (`sql-iaclab-prod-wus`), databases are not
(`sqldb-iaclab-prod`). The database name is part of every client's
connection string, and in a failover prod's database is restored onto
the Canada Central server (`sql-iaclab-prod-cnc`) under the **same**
name - so, with the DNS alias planned in stage 06 standing in for the
server name, clients never change their connection string. Renamed from
`sqldb-iaclab-<env>-wus` on 2026-09-27, while the databases were still
empty (a rename replaces the database).

## The pre-staged Disaster Recovery server

`environments/prod-dr` calls this module with `create_database = false`:
it gets the server `sql-iaclab-prod-cnc` with the same Entra-only admin,
firewall rules, auditing and `sql-connection-string` secret as prod, but
**no database** - a server alone costs nothing. The database only ever
arrives by restoring prod's backups onto it (a drill or a real
failover). See `docs/roadmap.md`, stage 06.

**The DR switch.** `environments/prod-dr` has `dr_mode` in its
`locals` (`"off"` / `"drill"` / `"failover"`, see
[docs/03-dr-runbook.md](../../../docs/03-dr-runbook.md)). Anything but
`"off"` passes `restore_from_recoverable_database_id` to this module:
the database is then created with `create_mode = "Recovery"`, i.e.
**geo-restored** from prod's geo-redundant backups, under the same name,
`sqldb-iaclab-prod`. Back to `"off"` deletes the copy. The copy's own
backups are **Geo**, in Canada East. That region is outside the allowed
list, but so is East US, where prod's geo-backups live and restore from
fine: the backup copies are Microsoft-managed, not resources the region
policy checks. Terraform's provider only accepts the source ID with the
segment spelled `recoverabledatabases` (lowercase).

**Building from another server's data** (stage 06c):

| Input | create_mode | Use |
|---|---|---|
| `restore_from_recoverable_database_id` | `Recovery` (geo-restore) | The DR copy; unplanned failback when Canada Central is down |
| `copy_from_database_id` | `Copy` (database copy) | Planned failback: exact, but the source must be reachable |
| `restore_test_database` | either | A **temporary second** database for the failback drill (`sqldb-iaclab-prod-failback-drill`, Local backups, all-category diagnostic setting); never touches the real one |

Setting or clearing either of the first two on an existing database
**replaces** it; that's how a failback overwrites prod's stale copy,
and why the runbook says to leave the value set afterwards.

## The two kinds of database

| | dev and test | prod |
|---|---|---|
| Offer / tier | **Free offer**: serverless General Purpose (`GP_S_Gen5`) | **Basic** (5 DTUs - Database Transaction Units, a fixed bundle of CPU, memory and IO) |
| Compute | 0.5 to 1 vCore (virtual CPU core), **pauses after 60 idle minutes** (fixed - see below), resumes on the next login | Always on |
| Size | 32 GB maximum | 2 GB maximum |
| Backups | Locally redundant, 7 days (the free offer requires this) | **Geo-redundant**, 7 days (Basic's maximum) |
| Geo-restore possible | No | **Yes** |
| Cost | $0 - if the monthly allowance runs out, it pauses until the 1st rather than billing | About $5/month |

**Why the free offer needs `azapi`.** Terraform's `azurerm` provider has
no argument for the free offer, and a database can't be converted to it
after creation - it has to be created that way. `azapi` is Microsoft's
own Terraform provider for calling any Azure API directly, so it can set
`useFreeLimit` and `freeLimitExhaustionBehavior = "AutoPause"`. It signs
in the same way as `azurerm` (your `az login`). It creates only the
free-offer databases; everything else stays on `azurerm`.

**Free offer limits** (per database, per month, renewed on the 1st):
100,000 vCore-seconds of compute, 32 GB of data, 32 GB of backup
storage. Up to 10 free databases per subscription. The first one fixes
the region for all of them (West US, here). Microsoft excludes "Azure
for Students **Starter**" from the offer; this subscription is regular
Azure for Students, which qualifies.

**Pausing, and what it costs.** A paused database uses no compute. The
first connection after a pause fails with error **40613** ("database
unavailable") while it resumes, which takes about a minute - retry, and
it works (apps need retry logic; the connection string's 60-second
timeout gives room). While it's awake with nothing happening, it still
burns the 0.5 vCore minimum until the idle timer runs out, so each
wake-up costs at least 60 minutes × 0.5 vCore = 1,800 vCore-seconds
(about 55 wake-ups a month).

**The 60-minute idle wait can't be shortened** on these databases.
Azure only accepts its default auto-pause delay on a free-offer database
set to pause when the allowance runs out; stage 05's first deploy tried
15 minutes and Azure refused ("Only default value for auto pause delay
is allowed for Free Limit database with auto pause exhaustion
behavior"). The only way to change it is the other exhaustion
behavior, "continue using database for additional charges" - which bills
past the allowance and can never be switched back, so it's not used. Leaving SSMS (SQL Server Management Studio) or
another tool connected keeps it awake, so disconnect when done. Viewing
auditing records or the auditing policy in the portal also wakes it.

**The pipeline doesn't wake it** (checked 2026-09-26): dev and test
stayed paused through a PR dry run and a full deploy that even added a
diagnostic setting to each database - no "Resume" events in the
Activity Log. Terraform only reads and changes the database's Azure
settings, never logs in to it. In practice both paused well within the
hour after the last activity.

**Why dev and test can't be geo-restored, and why that's fine.** Their
backups exist only in West US. They hold no data that matters: if West
US is lost, they're rebuilt from code in another region, empty. Prod is
the one whose data has to survive, so prod pays for geo-redundant
backups.

**Changing `use_free_offer` replaces the database, data included** (the
two kinds are different Terraform resources). Treat it as fixed.

## Sign-in: Microsoft Entra ID only

The server has **no SQL logins or passwords at all**
(`azuread_authentication_only = true`). The server's Entra admin is the
security group **`grp-iaclab-sql-admins`** (stage 08c, owner 2026-10-10),
shown inside SQL by that name: members are the owner and the pipeline
identities `id-iaclab-pipeline-wus`/`-cnc`. Admin rights come from
membership, not from whoever ran Terraform last. The group is Terraform code in tier 0,
[terraform/shared/identity](../../shared/identity/README.md), which runs as
the owner (the pipeline identities have no Microsoft Graph permissions).

Connect as yourself, for example:

```powershell
sqlcmd -S sql-iaclab-dev-wus.database.windows.net -d sqldb-iaclab-dev --authentication-method ActiveDirectoryDefault
```

In SSMS: server `sql-iaclab-dev-wus.database.windows.net`,
authentication "Microsoft Entra MFA" (multi-factor authentication), your
ETSU account.

Other people or apps get their own database user, created **inside** the
database by the admin, not by Terraform - no Entra admin rights are
needed for this:

```sql
CREATE USER [someone@etsu.edu] FROM EXTERNAL PROVIDER;
ALTER ROLE db_datareader ADD MEMBER [someone@etsu.edu];
```

That script, for the app's managed identity, arrives in stage 07.

## Network access: the SQL firewall, not a private endpoint (yet)

The server has a public address, but Azure SQL's built-in firewall
refuses every connection that isn't on one of its rules - before any
login is attempted:

- **`allow-admin-pc`**: the owner's public IP address, from the Library
  secret `ADMIN_IP_ADDRESS` (input `admin_ip_address`, `sensitive`).
  **`none` = no rule at all**, so outside Azure nobody has a network path
  to SQL - set your address only while you need SQL access (stage 08c,
  owner 2026-10-10). The address used to be looked up on the PC agent;
  pipeline agents are now Azure VMs with a new address every run, so the
  owner states it instead. When your home IP changes, update the secret
  and run the pipeline; the rule changes in place.
- **`allow-subnet-app`**: anything in `subnet-app`. The subnet has the
  `Microsoft.Sql` service endpoint, so its traffic reaches Azure SQL over
  Azure's own network carrying the subnet's identity, which this rule
  checks. `nsg-app-<env>` allows it out with `AllowSqlServiceOutbound`
  (to the `Sql.WestUS` service tag on ports 1433 and 11000-11999, the
  second range for SQL's Redirect policy) - see the networking module.

Nothing else gets in. **Prod moves to a private endpoint in stage 07**:
a private IP address for the server inside `subnet-data`, so the app's
traffic never uses the public address. It costs about $8/month and
carries no traffic until there's an app, which is why it waits.

## Connection string in Key Vault

```
Server=tcp:sql-iaclab-dev-wus.database.windows.net,1433;Database=sqldb-iaclab-dev;Authentication=Active Directory Default;Encrypt=True;TrustServerCertificate=False;Connection Timeout=60
```

`Active Directory Default` makes the client sign in as whatever identity
it's running as - you via `az login`, later the app's managed identity -
so there's no secret *in* the secret. It's still in Key Vault so every
environment's app reads the same secret name, `sql-connection-string`,
and gets its own environment's database without any code change.

## Diagnostics: every resource, and why each category

Categories were checked with `az monitor diagnostic-settings categories
list`. Since 2026-10-14 **every** category is sent, listed one by one
(never the `allLogs` group, which Azure reports alongside a switched-off
`audit` group): Azure Policy's HITRUST diagnostic check fails a setting
with any category off, and a dev measurement of all of them (2026-10-09 to
10-14) came to 0.04 MB - free. A category Microsoft adds later shows up as
off, so it's reviewed before it's sent. All go to the environment's
workspace.

| Resource | Sent | Left out, and why |
|---|---|---|
| `master` | All 11. The audit ones: `SQLSecurityAuditEvents` (audit of **all** databases - see below), `DevOpsOperationsAudit` (Microsoft support engineers' actions) | Nothing |
| `sqldb-iaclab-<env>` | All 11: `Errors` (error number, severity, message - the audit only says a query *failed*, not why), `Deadlocks`, `Blocks`, `Timeouts`, `SQLInsights`, `AutomaticTuning`, Query Store and wait statistics (performance telemetry), and `SQLSecurityAuditEvents` / `DevOpsOperationsAudit`, which stay empty here (they arrive through `master`; the measurement confirmed no duplicates) | Nothing |
| `sql-iaclab-<env>-wus` (the server) | none possible | Azure offers only metrics on the server itself. Changes to it (firewall, admin, settings) are in the subscription Activity Log, in the platform workspace |

**Why the database doesn't send its own audit events** - verified
2026-09-26: a login to `sqldb-iaclab-dev-wus` (the database's name
at the time) from outside produced
logins, queries and procedure calls all recorded with
`database_name_s = sqldb-iaclab-dev-wus` but **emitted through
`master`'s setting**. Server-level auditing routes every database's
audit records through `master`, so a second `SQLSecurityAuditEvents` on
the database would only risk duplicates.

Diagnostic settings don't wake a paused free-offer database.

## Auditing

Server-level auditing records every login (successful and failed) and
every query batch on every database on the server, and sends it to the
environment's Log Analytics workspace (table `AzureDiagnostics`, category
`SQLSecurityAuditEvents`). It's the database equivalent of the Key Vault
audit log. Azure's pattern for a Log Analytics destination is a
diagnostic setting on the hidden `master` database plus the auditing
policy; the setting is created first.

```kusto
AzureDiagnostics
| where Category == "SQLSecurityAuditEvents"
| project TimeGenerated, action_name_s, succeeded_s, server_principal_name_s,
          database_name_s, client_ip_s, statement_s
| order by TimeGenerated desc
```

## The agents' subnet (stage 08f)

`agent_subnet_id`: a virtual-network rule, `allow-subnet-agents`, admitting
the agent subnet in **this server's region**. `Microsoft.Sql` service
endpoints work only within one region, and each server's post-deploy
checks (the Disaster Recovery drill's logins) run in its own region's
chain - prod's on the West US pool, prod-dr's on Canada Central's. Before
stage 08f those checks needed the owner's PC.
