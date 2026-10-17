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
| **West US** | dev, test, prod; `shared/wus` (Network Watcher, platform log workspace); the West US chain's state (`tfstate-wus`) plus replicas of the other two; normally the target of prod's DNS alias | Prod is down → fail over to Canada Central (below) |
| **Canada Central** | prod-dr (the pre-staged Disaster Recovery copy of prod); `shared/cnc`; the Canada Central chain's state (`tfstate-cnc`) plus replicas | Nothing to do for prod; the West US chain keeps working |
| **North Central US** | The region-less roots' state (`tfstate`: shared/state, shared/subscription, shared/sqlalias) plus replicas | Nothing to do: every environment and every failover still deploys; only those three roots wait (below) |

**State follows its failure domain** (since 2026-09-30): each chain keeps
its Terraform state in its own region, and every state container is
copied to the other two regions after every apply (ADR-0013). So no single-region outage needs
break-glass; a region's outage only stops Terraform for resources that
are down anyway. To let module and pipeline PRs pass during any outage,
**declare it**: a PR adding the region's code (`wus`, `cnc` or `ncus`) to
[`regions-down.txt`](../regions-down.txt).

Two dependencies are **outside these three regions**:

- **East US**, West US's official pair. Prod's geo-redundant backups
  live there, so a geo-restore needs it.
- **Azure DevOps**, your **PC** (it runs the only pipeline agent) and the
  internet services the pipeline uses. Terraform's provider downloads
  are cached on the agent. The SQL firewall's admin address comes from
  the Library secret `ADMIN_IP_ADDRESS` (stage 08c), so no outside
  IP-lookup service is involved any more.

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

## North Central US is down

Nothing to do. The West US and Canada Central chains keep their state at
home, so dev, test, prod, prod-dr and failover all deploy normally. Only
the three region-less roots (`shared/state`, `shared/subscription`,
`shared/sqlalias`) can't run, because their state lives there - and none
of them is needed while prod and its DR copy are healthy (moving the SQL
alias matters only when West US is down, a different outage). Declare
`ncus` in [`regions-down.txt`](../regions-down.txt) so module and pipeline
PRs pass; remove it when the region is back.

## A region is lost for good: move a chain's state home

Rare: Microsoft declares a region unrecoverable, or you decide not to wait.
Every state container exists in all three accounts: after every apply
the pipeline copies each state file from its home to the other two
(ADR-0013), and the nightly drift run checks that every copy matches.
The lost home's state is therefore in two other regions, current as of
each root's last apply. No lock or replication policy has to change, so
this needs no command-line step.

1. **Check the copies are current.** Look at the last nightly run's
   **"State replicas match their home"** job. It names any replica that
   differed from its home. Also look at the last deploy of each root in
   the lost region: a warning on its "Copy state to the other two
   regions" step means that copy was missed, and the replica is one apply
   behind.
2. **Point the chain at a surviving replica, by PR where possible.**
   - Lost **West US** or **Canada Central** home: change that chain's
     `stateWusRg` / `stateWusSa` (or `stateCnc...`) variable in
     `scripts/generate-pipeline.py`, regenerate, PR. The container name
     stays the same.
   - Lost **North Central US**: Azure DevOps **Pipelines → the pipeline →
     Edit → Variables**, set `TFSTATE_RG` / `TFSTATE_SA` to the surviving
     account (e.g. `rg-iaclab-tfstate-wus` / `stiaclabtfstatewus`). These
     are pipeline variables, not in the YAML.
   - In the same PR, update `STATE_HOMES` in `scripts/generate-pipeline.py`:
     the chain's new home, and copy targets that exist.
   The pipeline identities' Storage Blob Data Contributor role already
   covers every state container in all three accounts.
3. **Run a plan before any apply** (**Run pipeline → Run all chains**). If
   a replica was one apply behind, something Azure has but the state
   doesn't know about shows up as "already exists" on apply. Fix it with
   an `import` block, by PR.
4. **Afterwards,** by PR to `terraform/shared/state`, adjust the accounts
   to the regions that now exist. While North Central US is unavailable,
   `terraform/shared/state` itself can't be planned (its own state is
   there); it rarely needs to change.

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
    -backend-config="resource_group_name=rg-iaclab-tfstate-cnc" `
    -backend-config="storage_account_name=stiaclabtfstatecnc" `
    -backend-config="container_name=tfstate-cnc" `
    -backend-config="key=prod-dr.tfstate"
  # Use the root's HOME (terraform/shared/README.md, "Changing any of
  # them"): West US chain -> rg-iaclab-tfstate-wus / stiaclabtfstatewus /
  # tfstate-wus; region-less roots -> rg-iaclab-tfstate /
  # stiaclabtfstated4zp8b / tfstate. The old copies of moved files in
  # tfstate are frozen backups - never init against them.
  terraform plan -out=breakglass.tfplan   # read it carefully
  terraform apply breakglass.tfplan
  ```

  Then **copy the state to the other two regions**, as the pipeline does
  after every apply (ADR-0013). Without this, the nightly check fails, and
  a later region loss would find an older copy. Example for prod-dr
  (home Canada Central):

  ```powershell
  $f = "$env:TEMP\state-replica.tfstate"
  az storage blob download --auth-mode login --account-name stiaclabtfstatecnc --container-name tfstate-cnc --name prod-dr.tfstate --file $f --overwrite
  foreach ($sa in 'stiaclabtfstated4zp8b', 'stiaclabtfstatewus') {
      az storage blob upload --auth-mode login --account-name $sa --container-name tfstate-cnc --name prod-dr.tfstate --file $f --overwrite
  }
  Remove-Item $f
  ```

  Then, once Azure DevOps is back, **commit the exact change in a PR**
  so `main` matches what's deployed. The merge run's plan should show
  "No changes".

## Your data access: activate it first (PIM, stage 08g)

Since stage 08g (2026-10-11) your account holds **no standing data
access** except tier-0 state. You are still permanent subscription
**Owner**, but Owner reads no blob and no secret. Everything else is a
**Privileged Identity Management (PIM) eligible** role: you switch it on
when you need it, for at most 4 hours, with a reason and multi-factor
authentication. Each switch-on is a role assignment write, so the
security-changes alert emails you; that's your record of privileged use.

| You're about to... | Activate | On |
|---|---|---|
| Run tier 0 (`shared/identity`, `shared/cicd-*`) | Nothing: `role-iaclab-tier0-state` is always on, for tier-0 state only | - |
| Use the run parameter "run every stage on the owner's PC agent" (`runOnPc`), or run Terraform from the PC because Azure DevOps is down | Storage Blob Data Contributor, and Key Vault Secrets Officer for the environments involved | The state resource groups the run touches (`rg-iaclab-tfstate`, `-wus`, `-cnc`), plus each environment's `rg-iaclab-<env>-<region>` (flow-log account and Key Vault) |
| Create an auditor link (`scripts/New-AuditorLink.ps1`) | Storage Blob Data Contributor | `rg-iaclab-evidence-wus` (and `-cnc` for the Canada Central copy) |
| Read or fix a secret by hand (break-glass only) | Key Vault Secrets Officer | That environment's resource group |

**To activate** (Azure portal):
1. Search for **Privileged Identity Management** → **My roles** →
   **Azure resources** → **Eligible assignments**.
2. On each role and resource group you need, select **Activate**.
3. Set the duration (4 hours at most; ask for less if you can) and write
   a reason. The reason is kept in the audit log, so name the run or PR.
4. Pass the multi-factor authentication prompt, then wait for the status
   to show **Active**.
5. Allow a few minutes before starting the run. Azure Storage and Key
   Vault check roles on each request, so no new sign-in is needed, but
   the new assignment takes time to reach them. A "403 /
   AuthorizationPermissionMismatch" in the first minutes means it hasn't
   arrived yet.

**When you're done:** **My roles** → **Active assignments** →
**Deactivate**, or just let it expire. Either way PIM deletes the role
assignment. The eligible roles sit on resource groups, not on the locked
storage accounts, so the CanNotDelete locks never block that.

Why the pipeline never needs this: the pipeline identities hold their own
roles (`terraform/shared/identity`). Your activations are only for
break-glass and investigations.

## Your PC's address and the firewalls (stage 08f)

Every storage account and Key Vault refuses all networks except the two
agent subnets, your PC (`ADMIN_IP_ADDRESS` in `vg-iaclab-contacts`) and
trusted Azure services. Firewalls apply to the **data plane only**:
Azure Resource Manager (the portal, `az` management commands, role and
policy changes) is never blocked.

**Your home IP changed** - tier 0 or a local plan fails with `403
AuthorizationFailure` on the state accounts. Fix: set
`ADMIN_IP_ADDRESS` to the new address, then **Run pipeline** on `main`
with **Run all chains, whatever changed** and approve the gates. The
pools apply your new address everywhere (they are admitted by subnet, not
by IP), and the PC works again.

**Your IP changed AND both pools are down** (the one case the pipeline
can't fix): in the portal, on the state account you need, **Networking**
→ add your current address → Save. That's a control-plane change, so the
firewall can't block it. Then set `ADMIN_IP_ADDRESS` too; the next run
makes the code and Azure agree again (the nightly drift run reports the
portal change until then). A real outage only - the change is in the
Activity Log and emails you (alert-iaclab-security-changes).

**An emergency `Allow`**: each firewall's default is a Terraform setting
(`firewall_default_action` in each root's `firewall.tf`; the state
accounts' per-account map in `terraform/shared/state/network.tf`). A PR
setting one back to `Allow` keeps the rules written but enforces none.

## The SQL firewall's admin address

Since stage 08c (2026-10-10) every plan with a SQL server takes the
owner's address for the `allow-admin-pc` firewall rule from the Library
secret `ADMIN_IP_ADDRESS` (`vg-iaclab-contacts`), passed as
`TF_VAR_admin_ip_address`. `none` means no rule. For a local plan, set
`$env:TF_VAR_admin_ip_address = 'none'` (or your address) first. (Before,
the PC agent looked up its own address through three outside services;
pipeline agents in Azure have a different address on every run, so that
stopped meaning "the owner's PC".)
