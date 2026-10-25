# modules/archive — one region's write-once archive

Closes GAP-AU-IMMUTABLE and GAP-CP-IMMUTABLE-BACKUP once locked (owner,
2026-10-16). Called once per region by the root that owns that region:

| Caller | Resource group | Storage account | Region |
|---|---|---|---|
| [`shared/wus`](../../shared/wus/main.tf) | `rg-iaclab-archive-wus` | `stiaclabarchivewus` | West US |
| [`shared/cnc`](../../shared/cnc/main.tf) | `rg-iaclab-archive-cnc` | `stiaclabarchivecnc` | Canada Central |
| [`shared/state`](../../shared/state/main.tf) | `rg-iaclab-archive-ncus` | `stiaclabarchivencus` | North Central US |

**Why one per region:** Azure Monitor writes a resource's logs only to a
storage account in the resource's own region (the subscription's
Activity Log, which has no region, goes to West US).

## What lands here

| Container | Written by | What |
|---|---|---|
| `insights-logs-<category>`, `insights-activity-logs` | Azure Monitor, through the trusted-services firewall bypass; it creates these containers itself | A second copy of every production and shared resource's diagnostic logs - the same categories its setting sends to Log Analytics |
| `tfstate-archive` | The pipeline, after every apply, through the write-only role `role-iaclab-state-archive-writer` (create files; no read, no delete) | A copy of each Terraform state file |

Dev and test send nothing: their logs aren't audit evidence
(STD-RETENTION).

## What each archive enforces

| Setting | Value | Why |
|---|---|---|
| Version-level immutability | 365 days, **Locked** (PR 2c, 2026-10-25), append writes allowed | Nothing written can be changed or deleted for a year (NIST AU-9, CP-9). Azure Monitor appends to one file per category per hour, so new blocks may be added to the end of a protected file. Locked: the policy can never be removed or shortened, only lengthened (Unlocked 2026-10-16 to 10-25 to prove the wiring). |
| Lifecycle rule `delete-after-retention` | Delete files and versions 366 days after creation | Matches the 365-day log standard; a file under an active policy can't be deleted, so the rule waits a day past it. |
| Shared keys | Off | Identity-only. Azure Monitor writes through the trusted-services path, not a key. |
| Versioning, soft delete (7 days) | On | Versioning is required by the immutability policy; soft delete covers anything outside it. |
| Infrastructure encryption | On | A second encryption layer at rest; free; settable only at creation. |
| Redundancy | GRS (geo-redundant) | Three more copies in the paired region: the log history survives the loss of its region (BIA finding F3). |
| Firewall | Deny | Admitted: the two agent subnets, the owner's PC and trusted Azure services. Every request still needs an Entra ID identity with a data role. |
| Diagnostic setting `diag-to-log-iaclab-platform-wus` | StorageRead, StorageDelete | Who opened archived files (they hold personal data: callers' sign-in names, alert recipients, the owner's address) and any delete attempt. Writes are left out: Azure Monitor appends all day, and each write is itself the archived file. Never sent to the archive itself, which would log its own writes in a loop. |
| Delete lock `lock-iaclab-cannotdelete` | When the caller's `storage_delete_locks` is true | Lifting it needs the owner's manual verification in the pipeline. |

## Locking

Locked since PR 2c (owner, 2026-10-25), after a week of verified
arrivals; `immutability_state = "Locked"` is the module default.
`"Locked"` is a one-way change: the policy can then only be lengthened,
and an account (deletable only when empty) outlives its last write by the
retention period. The provider makes this one change in place
(Unlocked to Locked) without replacing the account, and `prevent_destroy`
fails any plan that would replace it. **Locking is not retroactive:**
files written while the account was Unlocked keep an unlocked policy
until they expire.

## Deleting it

Not possible on purpose: `prevent_destroy` stops Terraform, the lock
stops every other tool, and Azure refuses to delete an account whose
immutability is enabled until it is empty.
