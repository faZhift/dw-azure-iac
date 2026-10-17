# ADR-0013: State replicas copied by the pipeline, not object replication

| | |
|---|---|
| Status | Accepted. Implemented 2026-10-17 (#140: copies, nightly check, policies deleted; #141: change feed off, delete locks back on) |
| Date | 2026-10-17 |
| Area | Resilience, cost |
| Decided by | System owner |
| Supersedes | The replication mechanism of [ADR-0003](0003-state-follows-its-failure-domain.md); its decision (state follows its failure domain, every container in all three regions) stands |
| Evidence | [state README](../../terraform/shared/state/README.md), [break-glass runbook](../02-break-glass.md), `scripts/generate-pipeline.py` (`state_replicate`, the Drift Report's replica check) |

## Context

ADR-0003 keeps every chain's state in its own region and a copy in the
other two. Azure Storage object replication made those copies: six
policies, each account's home container to the other two accounts.

A cost review on 2026-10-17 found the copies were the largest single
cost in the subscription:

- **Object replication reads each source account's change feed
  constantly.** Each account made 15,000 to 117,000 list calls a day,
  more on busy pipeline days, though the state changes a few times a day.
- **Proven source-side.** The West US and Canada Central accounts made
  almost none while they were only destinations (2026-09-25 to 09-30).
  The calls began the day R1 made them sources.
- **99.9% of the calls were Azure's own** (`TrustedAccess`), not
  Terraform's.
- **Geo-redundant storage doubled the price.** List calls cost $0.11 per
  10,000 on GRS, against $0.055 on locally redundant storage, and the
  accounts moved to GRS on 2026-10-14. That made about $21 per account a
  month, roughly $60 of a $100 budget.

## Decision

- **The pipeline copies each state file** to the same container in the
  other two state accounts right after every apply. It downloads the file
  from its home and uploads it byte for byte. The step runs after a failed
  apply too, because Terraform may have written part of the state.
- **Identities:** tier-0 roots run on the owner's PC and copy under the
  owner's tier-0 state role. Every other root copies as the pipeline
  identity. Neither needed a new permission.
- **A missed copy is a warning, never a failed stage.** That region may be
  down, for example. The next apply copies again.
- **The nightly drift run checks every replica:** each file must have the
  same Content-MD5 as its home. A replica that differs fails the run.
  Regions declared down in `regions-down.txt` are skipped.
- **The six replication policies are deleted** (#140). The change feed,
  which had no other reader, is turned off in the following pull request,
  and the state accounts' delete locks, lifted for #140, go back on.
- **Unchanged:** geo-redundancy (GRS), versioning, soft delete, delete
  locks, identity-only access and the firewall.

## Consequences

- **Cost:** a few cents a month for two uploads and one download per apply,
  instead of about $60.
- **Fresher replicas:** seconds behind their home after each apply,
  instead of up to a few minutes.
- **Replicas are writable**, no longer read-only. The backends point only
  at the homes, and the nightly check names any replica that differs.
- **The break-glass procedure for a region lost for good is simpler:**
  there is no policy to delete, so the chain is pointed at a surviving
  replica.
- **Writes made outside the pipeline are not copied automatically.** A
  break-glass apply from the PC gets a manual copy step in the runbook.
  Until that step runs, the nightly check fails.

## Alternatives considered

- **A ring of three policies instead of six:** every account would still be
  a source and still polled, so little or no saving; each chain also keeps
  one replica instead of two. Rejected.
- **Keep replication and move the state accounts back to locally redundant
  storage:** halves the cost, to about $30, and reopens the geo-redundancy
  finding closed on 2026-10-14. Rejected.
- **Geo-redundant storage alone, no replicas:** reaching the copy needs a
  customer-initiated failover that takes hours, which breaks ADR-0003's
  "any single region can be lost". Rejected.
