# terraform/shared/state — Terraform state storage

One of the shared roots (see [../README.md](../README.md)). It holds
the storage every Terraform state file lives in, including its own:

| Resource | Name | Region | Why it's here |
|---|---|---|---|
| Terraform state (primary) | `rg-iaclab-tfstate` / `stiaclabtfstated4zp8b` / container `tfstate` | North Central US | Where every root's state lives. Can't be created by an environment, since environments need it to exist first. |
| State replica | `rg-iaclab-tfstate-wus` / `stiaclabtfstatewus` / `tfstate` | West US | Read-only copy, kept up to date by object replication |
| State replica | `rg-iaclab-tfstate-cnc` / `stiaclabtfstatecnc` / `tfstate` | Canada Central | Read-only copy, kept up to date by object replication |
| Data-plane roles | Storage Blob Data Contributor on each `tfstate` container | - | Lets whoever runs Terraform read and write state as themselves (see below) |
| Audit settings | `diag-to-log-iaclab-platform-wus` on each account's blob service | - | Who wrote or deleted state (see below) |

The primary state account's random suffix (`d4zp8b`) predates the
project's meaningful-names rule and is a deliberate exception; renaming
it would mean recreating it and moving every state file.

**This root spans all three regions** (replication is cross-region by
nature), so it can only be planned while all three are reachable.
Nothing else waits on it, and it rarely changes.

## Changing it

Through a pull request, like everything else. The pipeline plans it
(**Plan Shared State**) only when this folder changes, and applies it
after approval. Never from a PC.

**Safety net:** the three state storage accounts and their `tfstate`
containers have `prevent_destroy`. Terraform refuses any plan that
would delete them, even an approved one.

**Delete locks:** each state account also carries an Azure Resource
Manager CanNotDelete lock, `lock-iaclab-cannotdelete` (CIS Foundations
9.3.9), which stops the portal, the CLI or any other tool from deleting
it. Reads, writes and setting changes are unaffected. Azure applies the
lock to the account's children too: its replication policy, role
assignments and diagnostic settings can't be deleted while it's on. A
change that must delete one sets `storage_delete_locks = false` in
`main.tf` (the same PR is fine: Terraform deletes the lock first), and a
later PR sets it back to `true`. Any PR that turns a lock off, and any
apply whose plan deletes one, waits for the owner's manual verification
in the pipeline. ReadOnly locks were considered and rejected: they block
the setting updates Terraform itself makes. During a North Central US
outage this root can't run, so the break-glass procedure lifts the
replica's lock by CLI ([`docs/02-break-glass.md`](../../../docs/02-break-glass.md)).

## State follows its failure domain (from 2026-09-30)

Each regional chain keeps its state in its own region, so a region being
down can only block Terraform for resources that are down anyway; no
single-region outage needs break-glass:

| Container | Home account (region) | Roots |
|---|---|---|
| `tfstate` | `stiaclabtfstated4zp8b` (North Central US) | shared/state, shared/subscription, shared/sqlalias (no region) |
| `tfstate-wus` | `stiaclabtfstatewus` (West US) | shared/wus, dev, test, prod |
| `tfstate-cnc` | `stiaclabtfstatecnc` (Canada Central) | shared/cnc, prod-dr |

All three accounts hold all three containers: each home is replicated
(object replication, read-only copies) to the other two accounts, so
every chain's state also survives losing its home region. That is two
outgoing and two incoming policies per account, Azure's maximum. The
state files were moved home by the pipeline on 2026-09-30 (roadmap R1;
copy-if-newer with a lineage check). The old copies of the West US and
Canada Central roots' files are still in `tfstate`, frozen at that date:
backups only, nothing reads them.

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

See [docs/02-break-glass.md](../../docs/02-break-glass.md), "North
Central US is down". It's the one documented exception to "every change
through a PR": making a replica writable needs one command-line step,
because the replication policy's Terraform record lives in the state
that's unreachable at that moment.

## Where this root's own state lives

This root's state is stored **in the primary state container it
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

## Audit logs of state access

The state accounts send audit logs to the platform workspace,
`log-iaclab-platform-wus` (managed in [`../wus`](../wus/README.md)):

| Source | Setting name | Categories sent | Left out, and why |
|---|---|---|---|
| Primary state storage (blob service) | `diag-to-log-iaclab-platform-wus` | StorageWrite, StorageDelete | StorageRead - the pipeline reads state constantly |
| Both state replicas (blob service) | `diag-to-log-iaclab-platform-wus` | StorageDelete | StorageWrite/Read - writes are object replication doing its job |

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

## Pipeline variables

Every root's `terraform init` finds the state account through two
pipeline variables, `TFSTATE_RG=rg-iaclab-tfstate` and
`TFSTATE_SA=stiaclabtfstated4zp8b` (**Pipelines → the pipeline → Edit →
Variables**), passed as `-backend-config` - this root included (key
`bootstrap.tfstate`). Pointing them at a replica switches every root at
once.
