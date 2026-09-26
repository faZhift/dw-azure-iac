# Bootstrap — shared, one-per-subscription infrastructure

Everything here exists once for the whole subscription, not once per
environment. Like everything else in this project, it's changed **only
through pull requests**: the pipeline plans it on every PR and merge,
and applies it (after approval) before dev whenever the plan has
changes:

| Resource | Name | Region | Why it's here |
|---|---|---|---|
| Terraform state (primary) | `rg-iaclab-tfstate` / `stiaclabtfstated4zp8b` / container `tfstate` | North Central US | Where every environment's state lives. Can't be created by an environment, since environments need it to exist first. |
| State replica | `rg-iaclab-tfstate-wus` / `stiaclabtfstatewus` / `tfstate` | West US | Read-only copy, kept up to date by object replication |
| State replica | `rg-iaclab-tfstate-cnc` / `stiaclabtfstatecnc` / `tfstate` | Canada Central | Read-only copy, kept up to date by object replication |
| Network Watcher | `rg-iaclab-networkwatcher-wus` / `NetworkWatcher_westus` | West US | Shared by dev/test/prod; must exist before their first plan (see below) |
| Network Watcher | `rg-iaclab-networkwatcher-cnc` / `NetworkWatcher_canadacentral` | Canada Central | For the pre-staged Disaster Recovery copy of prod (`environments/prod-dr`, stage 06); must exist before its first plan |
| Cost budget | `budget-iaclab-monthly` ($100/month; emails at 50%, 80%, 90% of actual spend) | subscription-wide | Cost guard for the whole subscription (see below) |
| Platform log workspace | `rg-iaclab-platform-wus` / `log-iaclab-platform-wus` (90-day retention, 1.5 GB/day cap) | West US | Subscription-wide audit logs that don't belong to any one environment (see below) |

The primary state account's random suffix (`d4zp8b`) predates the
project's meaningful-names rule and is a deliberate exception; renaming
it would mean recreating it and moving every state file.

## Changing it

1. Edit the code on a branch and open a pull request. The PR dry run
   includes **Plan Bootstrap**, so the change is visible before merging.
2. Merge. **Apply Bootstrap** runs first in the pipeline, pauses for
   approval (the `production` Environment's check), and only when the
   plan has changes - merges that don't touch the bootstrap skip it.
3. Everything after it (dev, test, prod) waits until it's done.

**Never `terraform apply` it from a PC** - every change goes through a
PR (decided 2026-09-27). A local **plan** is fine for checking things
(read-only; add `-lock=false` so it doesn't hold the state lock):

```powershell
terraform init
terraform plan -lock=false
```

Until 2026-09-27 this folder was applied by hand from a PC, including
its very first run (which had to be: it creates the storage its own
state lives in).

**Safety net:** the three state storage accounts and their `tfstate`
containers have `prevent_destroy`. Terraform refuses any plan that
would delete them, even an approved one.

## State in three regions

Terraform reads and writes state in **North Central US**. Azure Storage
**object replication** asynchronously copies every change (including old
blob versions) to **West US** and **Canada Central**, usually within
minutes.

Why not Azure's built-in geo-redundant storage (GRS)? GRS can only copy
to a region's official pair — South Central US for North Central US —
and this subscription's allowed-regions policy blocks that region.
Object replication can target any region, up to two per source account.

Why each replica has its own resource group **in its own region**: a
resource group's region holds the metadata for everything in it. If
that region is down, nothing in the group can be changed, even
resources physically elsewhere. A West US replica managed from a North
Central US resource group would be frozen during exactly the outage it
exists for. The Network Watcher gets its own West US resource group for
the same reason.

### Using a replica during a North Central US outage

**The one documented exception to "every change through a PR".** This
procedure is for when North Central US - where every state file,
including the bootstrap's own, lives - is unreachable. Terraform can't
make the change then: the replication policy it would delete is
recorded in the bootstrap's state, which is exactly what's unreachable.
Step 1 is therefore a CLI break-glass step; everything after it goes
back through Terraform, and step 4 puts the replication policy back
under Terraform's control.

Replica containers are **read-only** while replication is active
(writes fail with 409 Conflict). To switch Terraform over:

1. Make the replica writable by deleting its replication policy, **on
   the replica account** (the source account may be unreachable):

   ```powershell
   az storage account or-policy list --account-name stiaclabtfstatewus --query "[].policyId" -o tsv
   az storage account or-policy delete --account-name stiaclabtfstatewus --policy-id <policyId>
   ```

2. Point the pipeline at it: **Pipelines → the pipeline → Edit →
   Variables**, set `TFSTATE_RG=rg-iaclab-tfstate-wus` and
   `TFSTATE_SA=stiaclabtfstatewus`. Locally, pass the same values as
   `-backend-config` to `terraform init -reconfigure`. The Storage Blob
   Data Contributor role is already granted on each replica's `tfstate`
   container, so Entra ID access works there too.
3. Run a plan before any apply. Replication is asynchronous, so the
   replica may be missing the last few minutes of changes. A resource
   Azure has but the replica's state doesn't know about shows up as
   "already exists" on apply — fix with an `import` block (see
   `docs/01-cicd-setup.md`, "An Apply fails partway through").
4. After North Central US recovers, the replica is now the newest copy.
   Failing back means copying its state files back to the primary, then
   re-creating the replication policy (`terraform apply` here).

## Where this config's own state lives

This config's state is stored **in the primary state container it
creates**, as `bootstrap.tfstate` — so it's replicated to all three
regions like every other state file. It got there in two steps: the
first `apply` used local state (the account didn't exist yet), then
`backend.tf` was added and `terraform init -migrate-state` moved the
state in. Migration empties the local `terraform.tfstate`; a snapshot
taken just before migrating is kept as `terraform.tfstate.pre-migration`
(gitignored, only on the PC that ran it). It's a one-time fallback, not
a live copy, and goes stale with every later apply. The real backups are
the replicas.

State files contain secrets (this one includes the storage accounts'
access keys), which is why they're gitignored and why every state
container is private.

The one rule that follows: **never `terraform destroy` this config** —
it would delete the storage holding its own state partway through. To
retire or recreate the state account, first move this config's state
back to local (remove `backend.tf`, run `terraform init
-migrate-state`), then proceed.

## Platform logging

Some logs belong to the whole subscription, not to dev, test or prod, so
they go to `log-iaclab-platform-wus` - which also means they survive an
environment being destroyed or rebuilt:

| Source | Setting name | Categories sent | Left out, and why |
|---|---|---|---|
| Subscription **Activity Log** (every create/change/delete and role assignment, by whom) | `activity-log-to-log-iaclab-platform-wus` | Administrative, Security, Policy, ServiceHealth, Alert | Autoscale, Recommendation, ResourceHealth - low value here |
| Primary state storage (blob service) | `diag-to-log-iaclab-platform-wus` | StorageWrite, StorageDelete | StorageRead - the pipeline reads state constantly |
| Both state replicas (blob service) | `diag-to-log-iaclab-platform-wus` | StorageDelete | StorageWrite/Read - writes are object replication doing its job |

Ingesting the Activity Log into Log Analytics is free; the rest is
kilobytes to megabytes a month. The workspace keeps 90 days (an audit
trail should outlive a month) and has a 1.5 GB/day ingestion cap as a
cost guard.

### Querying: who changed Terraform state

`StorageWrite` on the primary state account also records Azure's own
bookkeeping, not just Terraform: object replication marking which blobs
it has copied (`SetBlobOrsProperties`), and the change feed writing its
own log files into hidden `$blobchangefeed` containers (`AppendBlock`,
`PutBlob`). A diagnostic setting can't filter by operation, so filter
when querying instead - by operation *and* by the `tfstate` container.
In the Azure portal: **log-iaclab-platform-wus → Logs**, then:

```kusto
// Every write or delete of a Terraform state file, and from where.
StorageBlobLogs
| where AccountName == "stiaclabtfstated4zp8b"
| where OperationName in ("PutBlob", "PutBlockList", "DeleteBlob")
| where Uri has "/tfstate/"
| project TimeGenerated, OperationName,
          StateFile = tostring(split(tostring(split(Uri, "?")[0]), "/tfstate/")[1]),
          AuthenticationType, RequesterUpn, CallerIpAddress
| order by TimeGenerated desc
```

**Who, not just where (stage 04d).** Terraform's `azurerm` backend
authenticates with the storage account's **shared key** by default, and
a key has no identity attached - early entries in this log show
`AuthenticationType = AccountKey` with an empty `RequesterUpn`. Every
backend now sets `use_azuread_auth = true`, so state is read and written
**as the signed-in identity** and entries show `AuthenticationType =
OAuth` with `RequesterUpn` set to the person (or, for pipeline runs, the
identity the agent is signed in as).

That needs a data-plane role: being subscription Owner lets you manage
the storage account but not read or write its blobs. This config grants
whoever runs it **Storage Blob Data Contributor** on the `tfstate`
container of the primary account and both replicas (container scope,
least privilege). Anyone else who needs to run Terraform needs the same
role.

**Shared keys are switched off** on all three state accounts
(`shared_access_key_enabled = false`), so identity is the *only* way
in - a key, even a leaked one, is refused with
`KeyBasedAuthenticationNotPermitted`. Practical consequences:

- This config's provider block sets `storage_use_azuread = true`, so
  Terraform itself uses Entra ID for the accounts' data (otherwise it
  would try the key and fail).
- `az storage blob ...` commands against these accounts need
  `--auth-mode login`.
- The Azure portal's blob browser defaults to "Access key" - switch the
  container page's authentication method to "Microsoft Entra user
  account".
- Object replication and diagnostic settings are unaffected; they work
  at the management level, not with keys.
- Rollback, if ever needed, doesn't require a key (it's a
  management-level setting): set `shared_access_key_enabled = true` in
  `main.tf` and merge it through a PR like any other change.

Who *ran* Terraform, even when nothing changed: every plan and apply
takes a lease on the state file (the state lock) and releases it after,
so lock events are a record of every run - and, since stage 04d, of
the identity behind it:

```kusto
StorageBlobLogs
| where AccountName == "stiaclabtfstated4zp8b"
| where OperationName in ("AcquireBlobLease", "ReleaseBlobLease")
| where Uri has "/tfstate/"
| project TimeGenerated, OperationName,
          StateFile = tostring(split(tostring(split(Uri, "?")[0]), "/tfstate/")[1]),
          AuthenticationType, RequesterUpn
| order by TimeGenerated desc
```

And the subscription-wide equivalent - who created, changed or deleted
any resource:

```kusto
AzureActivity
| where CategoryValue == "Administrative"
| where ActivityStatusValue == "Success"
| project TimeGenerated, OperationNameValue, ResourceGroup, _ResourceId, Caller
| order by TimeGenerated desc
```

KQL (Kusto Query Language) reads top to bottom: start from a table,
narrow it with `where`, choose columns with `project`.

## Cost budget

`budget-iaclab-monthly` watches the whole subscription's **actual**
spend against $100 per calendar month and emails when it reaches 50%,
80% and 90% (no forecast alerts - a deliberate choice). It only alerts;
it never stops or deletes anything. Azure evaluates spend about once a
day, so an email can lag the spend by up to a day. Emails come from
`azure-noreply@microsoft.com` - allow-list it so they don't land in
spam.

The recipient address is **not in the repo**: it's in
the secret pipeline variable `BUDGET_ALERT_EMAILS` (**Pipelines → the
pipeline → Edit → Variables**; value in Terraform list form, e.g.
`["you@example.com"]`), which the pipeline passes in as
`TF_VAR_budget_alert_emails`. For a local plan, `budget.auto.tfvars` in
this folder does the same job: git ignores it (`*.tfvars`) and Terraform
loads it automatically. On a fresh PC, copy `example.tfvars` to
`budget.auto.tfvars` and fill in the address before running `plan` -
without it, the plan stops with a message saying so.

## Pipeline variables

The pipeline's own `terraform init` finds the primary state account
through two pipeline variables, `TFSTATE_RG=rg-iaclab-tfstate` and
`TFSTATE_SA=stiaclabtfstated4zp8b` (**Pipelines → the pipeline → Edit →
Variables**). Environments pass them as `-backend-config` values; see
`azure-pipelines.yml`.
