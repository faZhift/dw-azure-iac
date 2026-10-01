# Break-glass: when a region or Azure DevOps is down

The rule for this project is that **every change goes through Terraform, in
a pull request (PR), applied by the pipeline**. The architecture is
built so that **any single region** can be down without breaking that
process, or the ability to fail over. This page covers what to do in
each case, including the two situations where something outside the
normal path is unavoidable.

## The three regions, and what lives where

| Region | What's there | If it's down |
|---|---|---|
| **West US** | dev, test, prod; `shared/wus` (Network Watcher, platform log workspace); a state replica; normally the target of prod's DNS alias | Prod is down → fail over to Canada Central (below) |
| **Canada Central** | prod-dr (the pre-staged Disaster Recovery copy of prod); `shared/cnc`; a state replica | Nothing to do: prod is unaffected, and the West US chain keeps working |
| **North Central US** | The **primary** Terraform state (every root's state file) | Nothing is broken in Azure, but Terraform can't read state → switch to a replica (below) |

Two dependencies are **outside these three regions**:

- **East US**, West US's official pair. Prod's geo-redundant backups
  live there, so a geo-restore needs it.
- **Azure DevOps**, your **PC** (it runs the only pipeline agent) and the
  internet services the pipeline uses. Terraform's provider downloads
  are cached on the agent. The admin-IP lookup falls back across three
  services and then a saved address (see
  `terraform/modules/database/scripts/admin-ip.ps1`).

## West US is down: fail over to Canada Central

Everything here still goes through a PR:

The step-by-step version, including failback and drills, is
[03-dr-runbook.md](03-dr-runbook.md). In short:

1. **Open one PR that changes two switches, and nothing else:**
   - `dr_mode = "failover"` in
     `terraform/environments/prod-dr/main.tf`: geo-restores prod's
     database onto `sql-iaclab-prod-cnc`.
   - `point_prod_alias_at_dr_server = true` in
     `terraform/shared/sqlalias/main.tf`: moves prod's fixed address,
     `sqlalias-iaclab-prod.database.windows.net`, to the Canada Central
     server. Clients (and prod DR's `sql-connection-string`, which
     already uses the alias) reconnect to the same name.

   The PR touches only the Canada Central and SQL alias chains, so its
   dry run plans only `shared/cnc`, `prod-dr` and `shared/sqlalias`,
   **nothing in West US**, so it can pass.
2. **Merge it.** Detect Changes runs only those two chains; approve
   **Apply Prod DR** and **Apply Shared SQL Alias**. They run in
   parallel: the alias moves in about 2 minutes, the restore takes about
   49 minutes. Until the restore finishes, clients reach the Canada
   Central server but not the database yet - no worse than the dead West
   US server.
3. If a run needs to be forced without a new commit: **Pipelines → the
   pipeline → Run pipeline**, tick **"DR only"**. It runs Validate,
   Detect Changes, the Canada Central chain and the SQL alias chain.
4. **Check where the alias points:** `nslookup
   sqlalias-iaclab-prod.database.windows.net` - the "Aliases" line
   should list `sql-iaclab-prod-cnc`. If the alias move failed while West
   US is down (untested: Microsoft doesn't say whether "acquire" needs
   the old server's region), clients can still connect directly to
   `sql-iaclab-prod-cnc.database.windows.net` until West US is back.

**What to expect (from the 2026-09-27 test, build 57):** the restore
itself took **about 49 minutes** for a nearly empty 2 GB (gigabyte)
database, and will take longer as the data grows. The restored data can
be up to about **1 hour** old (geo-backups lag behind the live
database). Don't use the Azure API that lists geo-restorable backups
(`recoverableDatabases`) as a pre-check: for this subscription it always
answers `SubscriptionDoesNotHaveServer`, even though the restore works.
The restore reads the backup copies Microsoft keeps in the paired region
(East US) and never contacts the West US server, so a West US outage
doesn't block it.

When West US is back, fail back the same way, by PR, in the order in
[03-dr-runbook.md](03-dr-runbook.md): copy the data back into West US
first, then move the alias, and only then set `dr_mode = "off"` (which
**deletes** the Canada Central copy).

A PR that changes a **module** (`terraform/modules/`) or the pipeline
file affects both regions, so its dry run would plan West US too and
fail. **Declare the outage first**: a PR adding the line `wus` to
[`regions-down.txt`](../regions-down.txt) (it touches nothing else, so it
merges straight away). From then on every run, PR dry runs included,
leaves the West US chain out, and module or pipeline PRs pass through the
normal branch policy. When West US is back: remove the line by PR, then
**Run pipeline → Run all chains** so West US catches up on what it
missed.

## Canada Central is down

Nothing to do for prod. PRs and merges that touch only West US run only
the West US chain. A change to a module would plan both regions, so
**declare the outage**: a PR adding the line `cnc` to
[`regions-down.txt`](../regions-down.txt). Every run then leaves the
Canada Central chain out, and module PRs pass the normal branch policy -
no policy override. When Canada Central is back: remove the line by PR,
then **Run pipeline → Run all chains** so it catches up.

## North Central US is down: switch Terraform state to a replica

Every root keeps its state in North Central US, so every Terraform run
fails until state points somewhere else. The replicas in West US and
Canada Central are complete copies, a few minutes behind at most.

**Step 1 is the one command-line (CLI) exception to "every change
through a PR"**: replicas are read-only while replication is active, and
the replication policy's and the delete lock's Terraform records live in
the very state that's unreachable. Only do this on the project owner's
explicit decision. That decision is the manual verification the pipeline
would otherwise ask for before a lock is removed.

1. **Make the replica writable** (pick the replica in the region that's
   still up; `stiaclabtfstatewus` shown). First lift its delete lock
   (`lock-iaclab-cannotdelete`): Azure applies a lock to the account's
   children, so the replication policy can't be deleted while it's on.
   Then delete the replication policy **on the replica account**; the
   source may be unreachable:

   ```powershell
   az lock delete --name lock-iaclab-cannotdelete --resource-group rg-iaclab-tfstate-wus --resource stiaclabtfstatewus --resource-type Microsoft.Storage/storageAccounts
   az storage account or-policy list --account-name stiaclabtfstatewus --query "[].policyId" -o tsv
   az storage account or-policy delete --account-name stiaclabtfstatewus --policy-id <policyId>
   ```

2. **Point every root at it.** Azure DevOps: **Pipelines → the pipeline
   → Edit → Variables**, set `TFSTATE_RG=rg-iaclab-tfstate-wus` and
   `TFSTATE_SA=stiaclabtfstatewus`. Every root (all the shared roots and
   all environments) takes its state location from these two variables.
   Your Storage Blob Data Contributor role already covers each replica.
3. **Run a plan before any apply** (**Run pipeline → Run all chains**).
   Replication is asynchronous, so the replica may be missing the last
   few minutes. Something Azure has but the replica's state doesn't know
   about shows up as "already exists" on apply. Fix it with an `import`
   block, through a PR.
4. **After North Central US recovers:** the replica is now the newest
   copy. Copy its state files back to the primary, set the two variables
   back, and re-create the replication policy with a PR to
   `terraform/shared/state` (a normal plan/apply puts it back, and puts
   the replica's delete lock back too).

While North Central US is down, `terraform/shared/state` itself can't be
planned, because it holds resources there. It rarely needs to change;
leave it until the region is back.

## Azure DevOps is down

No PRs, no pipeline. Your local git clone and Azure itself are fine.

- **Wait if you can.** Nothing in Azure depends on Azure DevOps being up.
- **If a change can't wait** (for example, a failover during a
  simultaneous West US outage), the break-glass is to run the same
  Terraform **from your PC**, only on the project owner's explicit
  decision:

  ```powershell
  cd terraform/environments/prod-dr      # the root being changed
  terraform init -reconfigure `
    -backend-config="resource_group_name=rg-iaclab-tfstate" `
    -backend-config="storage_account_name=stiaclabtfstated4zp8b" `
    -backend-config="container_name=tfstate" `
    -backend-config="key=prod-dr.tfstate"
  terraform plan -out=breakglass.tfplan   # read it carefully
  terraform apply breakglass.tfplan
  ```

  Then, once Azure DevOps is back, **commit the exact change in a PR**
  so `main` matches what's deployed. The merge run's plan should show
  "No changes".

## The admin-IP lookup

Every plan with a SQL server needs this machine's public IP for the
`allow-admin-pc` firewall rule. `admin-ip.ps1` tries `api.ipify.org`,
then `checkip.amazonaws.com` (Amazon), then `icanhazip.com`
(Cloudflare). If all three fail, it uses the last address it found,
saved in `%LOCALAPPDATA%\iaclab\last-admin-ip.txt`. A plan only fails
here if all three services are down **and** that machine has never
successfully looked up its IP.
