# modules/evidence — one copy of the compliance evidence store

Roadmap C3. Called twice, once per regional shared root, so each
region's copy lives and fails with its own region:

| Caller | Resource group | Storage account | Region |
|---|---|---|---|
| [`shared/wus`](../../shared/wus/main.tf) | `rg-iaclab-evidence-wus` | `stiaclabevidencewus` | West US |
| [`shared/cnc`](../../shared/cnc/main.tf) | `rg-iaclab-evidence-cnc` | `stiaclabevidencecnc` | Canada Central |

Both have one private container, `compliance-evidence`. What goes in it
and why: [compliance/README.md](../../../compliance/README.md),
"Evidence storage".

## What each copy enforces

| Setting | Value | Why |
|---|---|---|
| Version-level immutability | 365 days, **Locked** (PR 2c, 2026-10-25) | A snapshot can't be changed or deleted for a year after it's written, by anyone, including an Owner (NIST AU-9, protection of audit information). Locked: the policy can never be removed or shortened, only lengthened (Unlocked 2026-10-04 to 10-25). |
| Shared keys | Off | Identity-only access. Auditor links are user-delegation SAS (shared access signatures) signed with the owner's Entra ID identity, valid at most 7 days. |
| Versioning, soft delete (7 days) | On | Versioning is required by the immutability policy; soft delete covers anything outside it (CIS Storage Services benchmark). |
| Infrastructure encryption | On | A second encryption layer at rest; free; settable only at creation. |
| Redundancy | GRS (geo-redundant) | Three more copies in the paired region (since 2026-10-14; cents per month), on top of the separate upload to the other region. |
| Public network access | On, firewall **Deny** (stage 08f) | Admitted: the agent subnets, the owner's PC, trusted Azure services and - during an engagement only - the auditors' addresses (`AUDITOR_IP_ADDRESSES`). Every request still needs a signed link or an Entra ID identity, and is logged. |
| Diagnostic setting `diag-to-log-iaclab-platform-wus` | StorageRead, StorageWrite, StorageDelete | Read records every page an auditor opens, and through which link. Only publishes and auditor visits touch these accounts, so the volume is tiny. |
| Delete lock `lock-iaclab-cannotdelete` | When the caller's `storage_delete_locks` is true | Same rule as the state and flow-log accounts: turning it off needs the owner's manual verification in the pipeline. |
| Storage Blob Data Contributor | On the container, for whoever runs Terraform | The pipeline (running as the owner) uploads snapshots; the owner signs auditor links. A link never grants more than its signer holds, and links are read-only. |

## Why not one account replicated to the other

Azure object replication (used for Terraform state until 2026-10-17) can't be combined
with immutability on the receiving side: Microsoft documents that
replicated updates can fail against an immutable destination. So the
pipeline uploads every snapshot to both accounts directly.

## Deleting it

Not possible on purpose. `prevent_destroy` stops Terraform, the lock
stops every other tool, and Azure refuses to delete an account holding
snapshots still inside their retention period. Retiring a copy means
removing its lock by PR first, then waiting out the retention of its
newest snapshot: the policy is Locked, so it can't be removed.

## Network firewall (stage 08f)

`firewall_default_action`, `firewall_subnet_ids`, `admin_ip_address`. Every request still needs a Microsoft Entra ID identity with a role; the
firewall adds *where* it may come from: the two agent subnets
(`subnet-agents` in `vnet-iaclab-cicd-wus` / `-cnc` - either region's pool
may run any chain), the owner's PC (`ADMIN_IP_ADDRESS`: tier 0 and
break-glass runs) and Azure's trusted services. The default is **Deny**
(stage 08f PR 5, 2026-10-14), after a day of storage and Key Vault logs
showed every real caller is admitted; `Allow` is the emergency switch, by
PR. A plan without a valid `ADMIN_IP_ADDRESS` fails, so the PC is never
shut out silently.

`auditor_ip_addresses` (stage 08f PR 5): external auditors' public IPv4
addresses or ranges, admitted on the evidence accounts only and only for
the length of an engagement - from the Library secret
`AUDITOR_IP_ADDRESSES`; `none` (or a missing secret) admits nobody. See
[compliance/README.md](../../../compliance/README.md), "Giving an auditor
access".
