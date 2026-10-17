# terraform/shared/state — Terraform state storage

One of the shared roots (see [../README.md](../README.md)). It holds
the storage every Terraform state file lives in, including its own:

| Resource | Name | Region | Why it's here |
|---|---|---|---|
| State account | `rg-iaclab-tfstate` / `stiaclabtfstated4zp8b` | North Central US | Home of container `tfstate` (the region-less roots); copies of `tfstate-wus` and `tfstate-cnc` |
| State account | `rg-iaclab-tfstate-wus` / `stiaclabtfstatewus` | West US | Home of container `tfstate-wus` (the West US chain); copies of `tfstate` and `tfstate-cnc` |
| State account | `rg-iaclab-tfstate-cnc` / `stiaclabtfstatecnc` | Canada Central | Home of container `tfstate-cnc` (the Canada Central chain); copies of `tfstate` and `tfstate-wus` |
| Copies | Made by the pipeline after every apply, each home to the other two accounts (ADR-0013; object replication until 2026-10-17) | - | Every chain's state survives losing its home region |
| Data-plane roles | Storage Blob Data Contributor on all nine containers | - | Lets whoever runs Terraform read and write state as themselves (see below) |

None of this can be created by an environment, since every environment
needs its state storage to exist first.
| Audit settings | `diag-to-log-iaclab-platform-wus` on each account's blob service | - | Who wrote or deleted state (see below) |

The primary state account's random suffix (`d4zp8b`) predates the
project's meaningful-names rule and is a deliberate exception; renaming
it would mean recreating it and moving every state file.

**This root spans all three regions**, so it can only be planned while
all three are reachable.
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
lock to the account's children too: its role assignments and
diagnostic settings can't be deleted while it's on. A
change that must delete one sets `storage_delete_locks = false` in
`main.tf` (the same PR is fine: Terraform deletes the lock first), and a
later PR sets it back to `true`. Any PR that turns a lock off, and any
apply whose plan deletes one, waits for the owner's manual verification
in the pipeline. ReadOnly locks were considered and rejected: they block
the setting updates Terraform itself makes. A region lost for good needs
no lock change ([`docs/02-break-glass.md`](../../../docs/02-break-glass.md)).

## State follows its failure domain (from 2026-09-30)

Each regional chain keeps its state in its own region, so a region being
down can only block Terraform for resources that are down anyway; no
single-region outage needs break-glass:

| Container | Home account (region) | Roots |
|---|---|---|
| `tfstate` | `stiaclabtfstated4zp8b` (North Central US) | shared/state, shared/subscription, shared/sqlalias (no region) |
| `tfstate-wus` | `stiaclabtfstatewus` (West US) | shared/wus, dev, test, prod |
| `tfstate-cnc` | `stiaclabtfstatecnc` (Canada Central) | shared/cnc, prod-dr |

All three accounts hold all three containers: each home is copied to
the other two accounts after every apply, so every chain's state also
survives losing its home region. The
state files were moved home by the pipeline (roadmap R1, copy-if-newer
with a lineage check): the West US chain on 2026-09-30 (build 108), the
Canada Central chain on 2026-10-01 (build 111). The old copies of those
roots' files are still in `tfstate`, frozen at those dates: backups
only, nothing reads them.

## How the copies stay current

Terraform writes each state file only in its home container. Right after
every apply, the pipeline step **"Copy state to the other two regions"**
downloads that file and uploads it, byte for byte, to the same container
in the other two accounts (ADR-0013). It runs after a failed apply too,
because Terraform may have written part of the state. Tier-0 roots copy
from the owner's PC, as the owner; the rest copy as the pipeline identity.
A missed copy (that region down, say) is a warning, never a failed stage,
and the next apply copies again.

**The nightly drift run checks every copy.** Its job **"State replicas
match their home"** lists each container in all three accounts. Every
file must have the same Content-MD5 as its home, or the run fails, naming
the replica. Regions declared down in `regions-down.txt` are skipped with
a warning. A replica that differs is repaired by the next apply of that
root.

**Until 2026-10-17, Azure Storage object replication made these copies**,
six policies in all. It polled each account's change feed constantly:
15,000 to 117,000 list calls a day per account, about $60 a month at
geo-redundant prices, for files that change a few times a day. The
pipeline's copies cost cents and land seconds after each apply.

**Break-glass applies from the PC** must copy the state by hand
afterwards ([docs/02-break-glass.md](../../../docs/02-break-glass.md)).

Every state account is **also** geo-redundant (GRS, since 2026-10-14):
Azure keeps three more copies in the region's official pair (South
Central US for North Central US, East US for West US, Canada East for
Canada Central). An earlier version of this README said the
allowed-regions policy blocked GRS; it doesn't - the policy checks only an
account's own location, which a dev-first rollout proved. GRS alone isn't
the recovery plan, though: reaching a GRS copy needs a customer-initiated
failover that takes hours, while the copies in our own three regions
are usable immediately.

Why each replica has its own resource group **in its own region**: a
resource group's region holds the metadata for everything in it. If
that region is down, nothing in the group can be changed, even
resources physically elsewhere. A West US replica managed from a North
Central US resource group would be frozen during exactly the outage it
exists for. The Network Watcher gets its own West US resource group for
the same reason.

### When a region is down, or lost for good

A region being **down** needs nothing here: its own chain waits, the
others carry on, and `regions-down.txt` keeps module PRs flowing
([docs/02-break-glass.md](../../../docs/02-break-glass.md)). A region
**lost for good** means pointing its chain at a surviving copy, by PR
(same document, "A region is lost for good").

## Where this root's own state lives

This root's state is stored **in the primary state container it
creates**, as `bootstrap.tfstate` — so it's copied to the other two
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
| All three state accounts (blob service) | `diag-to-log-iaclab-platform-wus` | StorageWrite, StorageDelete | StorageRead - the pipeline reads state constantly |

Each account is the home of one chain's state, so every Terraform write
is logged where it happens. The pipeline's copies into the other
accounts are logged too, under the identity that made them.

### Querying: who changed Terraform state

`StorageWrite` on the state accounts also records Azure's own
bookkeeping, not just Terraform: until 2026-10-17, object replication
marking which blobs it had copied (`SetBlobOrsProperties`) and the change
feed writing its own log files into hidden `$blobchangefeed` containers
(`AppendBlock`, `PutBlob`). A diagnostic setting can't filter by operation, so filter
when querying instead - by operation *and* by the state containers.
In the Azure portal: **log-iaclab-platform-wus → Logs**, then:

```kusto
// Every write or delete of a Terraform state file, and from where.
StorageBlobLogs
| where AccountName startswith "stiaclabtfstate"
| where OperationName in ("PutBlob", "PutBlockList", "DeleteBlob")
| extend Path = tostring(split(Uri, "?")[0])
| where Path matches regex @"/tfstate(-wus|-cnc)?/"
| where isnotempty(RequesterUpn)      // a named identity, not Azure's own bookkeeping
| project TimeGenerated, AccountName, OperationName,
          StateFile = extract(@"/(tfstate(-wus|-cnc)?/.+)$", 1, Path),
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
whoever runs it **Storage Blob Data Contributor** on every state
container (`tfstate`, `tfstate-wus`, `tfstate-cnc`) in all three
accounts (container scope, least privilege). Anyone else who needs to run Terraform needs the same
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
- Diagnostic settings are unaffected; they work at the management
  level, not with keys.
- Rollback, if ever needed, doesn't require a key (it's a
  management-level setting): set `shared_access_key_enabled = true` in
  `main.tf` and merge it through a PR like any other change.

Who *ran* Terraform, even when nothing changed: every plan and apply
takes a lease on the state file (the state lock) and releases it after,
so lock events are a record of every run - and, since stage 04d, of
the identity behind it:

```kusto
StorageBlobLogs
| where AccountName startswith "stiaclabtfstate"
| where OperationName in ("AcquireBlobLease", "ReleaseBlobLease")
| extend Path = tostring(split(Uri, "?")[0])
| where Path matches regex @"/tfstate(-wus|-cnc)?/"
| project TimeGenerated, AccountName, OperationName,
          StateFile = extract(@"/(tfstate(-wus|-cnc)?/.+)$", 1, Path),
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

Every root's `terraform init` gets its state location as
`-backend-config` values:

- **Region-less roots** (this one, key `bootstrap.tfstate`; `subscription`;
  `sqlalias`): pipeline variables `TFSTATE_RG=rg-iaclab-tfstate` and
  `TFSTATE_SA=stiaclabtfstated4zp8b` (**Pipelines → the pipeline → Edit →
  Variables**), container `tfstate`.
- **West US chain** (`wus`, dev, test, prod): `stateWusRg` / `stateWusSa`
  / `stateWusContainer` in `azure-pipelines.yml`.
- **Canada Central chain** (`cnc`, prod-dr): `stateCncRg` / `stateCncSa`
  / `stateCncContainer` in `azure-pipelines.yml`.

Changing any of them is needed only if a region is lost for good
([docs/02-break-glass.md](../../../docs/02-break-glass.md)); the YAML
ones change by PR through `scripts/generate-pipeline.py`.

## Network firewall (stage 08f)

The three state accounts (`network.tf`). Every request still needs a Microsoft Entra ID identity with a role; the
firewall adds *where* it may come from: the two agent subnets
(`subnet-agents` in `vnet-iaclab-cicd-wus` / `-cnc` - either region's pool
may run any chain), the owner's PC (`ADMIN_IP_ADDRESS`: tier 0 and
break-glass runs) and Azure's trusted services. With Deny, a plan without
a valid `ADMIN_IP_ADDRESS` fails, so the PC is never shut out silently.

All three accounts are on **Deny** (`state_firewall_default_action`, a
map in `network.tf`, so an emergency `Allow` can be limited to one
account): `stiaclabtfstatecnc` first as a canary (stage 08f PR 6), the
West US and North Central US accounts once replication through it was
proven (PR 7, 2026-10-14).

Why one at a time (2026-10-14, when object replication still made the
copies): object replication between the accounts is not
documented to pass a storage firewall. The canary proved it does - it
runs on Azure's trusted path (`TrustedAccessSas` in the logs, admitted by
the `AzureServices` bypass): new versions replicated into and out of
`stiaclabtfstatecnc` behind Deny, every source blob reported "complete",
and no write was refused. A refused write on any state account emails
the owner within 15 minutes (`alert-iaclab-security-denials`).
