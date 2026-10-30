# ADR-0016: Wind the platform down, keep the showcase

| | |
|---|---|
| Status | Accepted |
| Date | 2026-10-29 |
| Area | Program, cost |
| Decided by | System owner |
| Evidence | [Wind-down design](../design-wind-down.md); built by PRs W-1 to W-11 |

## Context

The subscription is Azure for Students: one $100 credit for its 12
months, with a spending limit. The program had been planned as "$100 a
month", and that was wrong. By 2026-10-28, $61.53 was spent at about
$2.20 a day, so the credit would run out around 2026-11-14. Then Azure
disables the subscription, and the public showcase (ADR-0015) goes down
with everything else.

The owner's requirement: the showcase stays up, looking as it does now,
at the same address, until the subscription ends. It must still show
everything that was accomplished.

Facts from the pre-flight:

- Test already runs the review app on the Free (F1) tier with in-memory
  data, and the visitor sandbox is in memory too. Prod's plan can scale
  B1 -> F1 in place, keeping the same app and address.
- F1 has no VNet integration. So the app can't read the evidence
  accounts, and its content has to travel inside the package.
- Five storage accounts are Locked for 365 days, and prod's SQL
  long-term backups are Locked. None of them can be removed before the
  subscription ends.

## Decision

1. **Keep the showcase:**
   - the prod app on F1;
   - the final public edition and posture bundled in its package, copied
     from the write-once evidence and checked against its manifest;
   - "As operated through" its date on every page.
2. **Remove everything else** that costs money, one Terraform pull
   request at a time through the pipeline. Data under retention leaves
   only by its own rules: Locked accounts and backups stay, and matters
   are disposed of with destruction certificates.
3. **Keep the change process:**
   - one West US pool, with no schedule and no standby agents;
   - every change still a pull request (ADR-0001);
   - the free governance (policy, Defender's free tier, RBAC (role-based
     access control), PIM (Privileged Identity Management)) still
     measuring what's left.
4. **Keep the records honest.** Each retired control becomes
   "Decommissioned", with the dates it operated, in the same pull
   request that removes it. A budget covering the whole credit, and a
   $5 monthly tripwire, email the owner.

## Consequences

- **Monthly spend falls to about $1,** and the total stays at about $82
  to $86 of the $100.
- **The live platform ends,** and the showcase becomes a record of it:
  - the architecture, the compliance program, the evidence and the
    decision records stay readable;
  - the posture and the drift results stop at their last measurement,
    and are labelled as such.
- **F1 has limits:**
  - the first visit after an idle spell is slow;
  - 60 CPU-minutes a day, so a crawler can stop the site until midnight
    UTC, which is also a free cost cap.
- **The decommissioning itself becomes evidence:** each pull request,
  plan and gate, the holds released, the destruction certificates, the
  cryptographic erase of the matter keys, and the retained data.
- **Superseded:** the "$100 a month" framing everywhere in the program.
  It is corrected in W-1.
