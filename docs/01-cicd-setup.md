# 01 — CI/CD setup (Azure DevOps, self-hosted agent)

This is a manual runbook, not a script. Several steps create external
accounts/resources (an Azure DevOps org, a Personal Access Token, a running
agent service) that have to go through a browser under your own identity —
they're deliberately not automated so you can see, and later repeat,
exactly what each one does.

Read [README.md](../README.md#why-azure-devops-and-why-a-self-hosted-agent)
first if you haven't — it explains *why* this path (self-hosted agent, no
service connection, no service principal) is the one that works under this
tenant's `allowedToCreateApps: false` restriction.

---

## Step 1 — Create an Azure DevOps organization

Go to **https://dev.azure.com** and sign in. This is a separate account
system from Entra ID app registrations — any Microsoft account (including
your ETSU one) can create a free Azure DevOps organization; it isn't
gated by the tenant policy that blocks app registrations.

1. Click **New organization**.
2. Pick a name (e.g. `<yourname>-iac-lab`) — this becomes part of your org
   URL: `https://dev.azure.com/<org-name>`.
3. Choose a region close to you for the org's own data (this is unrelated
   to where your Azure *resources* live, which is set in Terraform —
   West US for this project).

**Why Azure DevOps and not GitHub Actions**, given you already chose Azure
DevOps: it has first-class self-hosted agent pools with a simple
registration flow, and pipeline YAML lives in the same product as the
repo, work items, and (later) environments/approvals — one place instead
of stitching GitHub + a separate secrets story together.

## Step 2 — Create a project and push this repo

1. In the new org, click **New project**. Name it `azure-iac-lab`,
   visibility **Private**, version control **Git**.
2. The empty project's "Repos" tab shows push instructions. From this
   repo's root:

   ```powershell
   git remote add origin https://dev.azure.com/<org-name>/azure-iac-lab/_git/azure-iac-lab
   git push -u origin main
   ```

   The first push will prompt a browser sign-in (Azure DevOps uses Entra
   ID for repo auth, but this is just *authenticating as yourself* to read/write
   a git repo — not creating an app registration, so it's unaffected by the
   tenant policy).

**Why push before the pipeline exists:** Azure Pipelines is defined by a
YAML file *in* the repo. The pipeline can't exist as "connected to this
repo" until the repo exists on the server.

## Step 3 — Create an agent pool and a Personal Access Token (PAT)

1. In the project, go to **Project settings → Agent pools → Add pool**.
   Choose **Self-hosted**, name it `local-pc` (or similar — the pipeline
   YAML will reference this name).
2. Click into the new pool → **Agents** tab → **New agent**. This shows a
   download link and the exact commands below — follow along, don't just
   copy blindly, since the version number changes over time.
3. You'll need a PAT to let the agent register itself. Click your user
   icon (top right) → **Personal access tokens → New Token**. Scope:
   **Agent Pools → Read & manage**. Expiration: 30 days is fine to start
   (you'll rotate it — a PAT is a credential, treat it like a password:
   never commit it, never paste it somewhere it'll be logged).

**Why a PAT and not something else:** the agent has to prove to Azure
DevOps that it's allowed to register itself into your pool. A PAT scoped
to just "Agent Pools" is the minimum-privilege way to do that — it can't
read your code or touch pipelines, only register/deregister agents.

## Step 4 — Install and run the agent on this PC

Run these yourself, in your own terminal — the config step prompts for
the PAT interactively, and typing a secret into a tool that logs its
input (like this session's transcript) defeats the purpose of it being a
secret.

```powershell
mkdir C:\azagent
cd C:\azagent
# Download link + exact version comes from the "New agent" dialog in step 3
Invoke-WebRequest -Uri https://vstsagentpackage.azureedge.net/agent/<version>/vsts-agent-win-x64-<version>.zip -OutFile agent.zip
Expand-Archive agent.zip -DestinationPath .
.\config.cmd
```

`config.cmd` will ask for:
- **Server URL**: `https://dev.azure.com/<org-name>`
- **Authentication type**: `PAT` → paste the token from Step 3.
- **Agent pool**: `local-pc`
- **Agent name**: default is fine.
- **Run as a service?** — say **no** for now, and instead run it
  interactively in a terminal you keep open, using
  **`.\run-clean.cmd`** (not `.\run.cmd` — see the PSModulePath
  troubleshooting section below for why this matters; `run-clean.cmd` is
  a wrapper added after hitting that bug, not something `config.cmd`
  creates for you, so if `C:\azagent\run-clean.cmd` doesn't exist yet,
  recreate it — contents are in the troubleshooting section). Running
  interactively (vs. as a service) matters too: the pipeline
  authenticates to Azure by reusing this Windows user's cached
  `az login` session (`%USERPROFILE%\.azure`). A Windows *service* runs
  under a different account by default and won't see that cache. You can
  switch to a service later, configured to "run as" your own Windows
  account specifically — that's the upgrade path, not today's setup.

## Step 5 — Authenticate the agent's identity to Azure

In the **same terminal session** the agent runs in (so it shares the
same `%USERPROFILE%\.azure` token cache):

```powershell
az login
az account set --subscription "Azure for Students"
```

This is the only Azure authentication step in the entire pipeline. There
is no service connection, no service principal, no client secret,
anywhere. Terraform's `azurerm` provider, when given no explicit
credentials, falls back to whatever `az` is currently logged in as — so
as long as this terminal (and therefore the agent process it spawns) has
a valid `az login` session, `terraform plan`/`apply` running as a
pipeline step just works.

**Consequence to plan around:** this session eventually expires (Entra ID
refresh tokens are long-lived but not infinite — expect to redo this every
couple of months, sooner if you explicitly sign out or change your
password). When a pipeline run fails with an auth error, this is the
first thing to check.

## Step 6 — Understand what the pipeline will and won't need a login for

`azure-pipelines.yml` (repo root) runs **independent chains, one per
failure domain**, so that any single region being down never blocks
changes anywhere else (see [docs/02-break-glass.md](02-break-glass.md)):

| Chain | Stages, in order | Region(s) |
|---|---|---|
| Shared state | Plan / Apply Shared State | spans all three (state replication) |
| Shared subscription | Plan / Apply Shared Subscription | none (budget, Activity Log) |
| West US | Shared West US → Dev → Test → Prod | West US |
| Canada Central | Shared Canada Central → Prod DR | Canada Central (prod DR also waits for Test when the West US chain ran) |
| SQL alias | Plan / Apply Shared SQL Alias | none at plan time (moves prod's DNS alias between West US and Canada Central) |

See [terraform/README.md](../terraform/README.md#the-promotion-model) for
why it's shaped this way (one branch, environments as folders, not
branches).

| Stage | Needs Azure auth? | When it runs |
|-------|--------------------|--------------|
| `Validate` | No: checks the agent's Terraform version matches `terraformVersion`, then `fmt`/`validate` of every root; its **Compliance** job runs the compliance completeness check and builds the evidence site (artifact `compliance-site`) | every merge and every pull request (PR) |
| `DetectChanges` | No: `git diff` of this commit against its parent | every run; sets the flags that decide which chains run |
| `Plan<X>` (first of each chain: `PlanSharedState`, `PlanSharedSubscription`, `PlanSharedWus`, `PlanSharedCnc`, `PlanSharedSqlAlias`, then `PlanDev`, `PlanProdDR`) | Yes, reads real Azure state | on merges **and PRs** (the PR's dry run), when the chain's flag is set |
| `Plan<X>` (later in a chain: `PlanTest`, `PlanProd`) | Yes | merges only, after the previous stage |
| `Apply<X>` | Yes, writes to Azure | merges only, and **only when its plan has changes**. `ApplyDev` / `ApplyTest`: no approval. Every other apply **pauses for manual approval** (the `production` Environment) |
| Post-apply checks (in `ApplyProdDR`, `ApplyProd`, `ApplySharedSqlAlias`) | Yes: Entra ID login / DNS lookup | after those applies; each is a no-op unless its Disaster Recovery switch is on (see [03-dr-runbook.md](03-dr-runbook.md)) |

All run on the self-hosted agent (`local-pc`; see below). Manual runs
(**Run pipeline**) have two switches: **Run all chains, whatever
changed** (`runAll`) and **DR only** (`drOnly`, the Canada Central and
SQL alias chains only, for a West US outage).

**What counts as a qualifying change:** only changes to Terraform code
(`terraform/**/*.tf`), provider lock files
(`terraform/**/.terraform.lock.hcl`), scripts Terraform runs
(`terraform/**/*.ps1`), or `azure-pipelines.yml` itself
start a run — see the `trigger.paths` block at the top of the
YAML. Docs, READMEs, `.vscode/`, and `scripts/` (local-only helpers the
pipeline never runs) are deliberately excluded, so a documentation fix
never walks dev → test → prod and asks for a prod approval. If you ever
add a new file type or folder the pipeline *does* depend on (a
`.tfvars` file, say), add it to `trigger.paths.include` too, or changes
to it will silently not deploy.

**Why Validate *should* run on a Microsoft-hosted agent, and why it
doesn't yet:** it needs no Azure credentials, so ideally it'd run on a
free, always-available Microsoft-hosted agent instead of tying up your
PC. But a brand-new Azure DevOps organization gets **zero**
Microsoft-hosted parallel jobs until Microsoft manually grants them —
anything targeting a hosted pool just queues forever, with no error.
So it runs on `local-pc` for now. The hosted-agent version is kept,
commented out, in `azure-pipelines.yml` for the day the grant comes
through.

**Why dev/test auto-apply but prod doesn't:** a deliberate choice, not a
default — fast feedback for the environments where mistakes are cheap,
one deliberate human checkpoint for the one where they aren't.

## Step 7 — Gate `ApplyProd` behind manual approval, before the first run

Do this **before** running the pipeline for the first time. Here's why
order matters: a `deployment` job targeting an Environment that doesn't
exist yet (like `dev` or `test`) just auto-creates it, with no checks, on
first use — fine, since those don't need a gate. But `production` needs
its approval check attached *before* the first prod deploy ever runs, or
that first run sails through ungated.

1. **Pipelines → Environments → New environment**, name it `production`
   (must match `environment: production` in `azure-pipelines.yml` exactly).
2. On the environment, **Approvals and checks → Approvals** → add
   yourself as an approver.
3. When the pipeline reaches `ApplyProd`, Azure DevOps will pause and wait
   for your sign-off there before running `terraform apply` — even though
   the pipeline triggered automatically all the way through dev and test.

**Why require a click here specifically:** `Validate` and every `Plan` are
read-only/side-effect-free, and `ApplyDev`/`ApplyTest` are cheap to
re-apply or tear down if wrong. `ApplyProd` changes real, billed
resources that (eventually) matter. The one manual gate in this whole
automated pipeline is placed at the one step that isn't reversible by
just re-running the pipeline.

## Step 8 — Create the pipeline and set its variables

1. In the project: **Pipelines → New pipeline → Azure Repos Git** → select
   this repo → **Existing Azure Pipelines YAML file** → `/azure-pipelines.yml`.
2. On the review screen, **don't run it yet** — click the dropdown next to
   **Run** and choose **Save** instead.
3. **Edit → Variables → New variable**, add two (values are the outputs
   of `terraform/shared/state`, which creates the state storage - see
   [terraform/shared/state/README.md](../terraform/shared/state/README.md)):
   - `TFSTATE_RG` = the resource group name (e.g. `rg-iaclab-tfstate`)
   - `TFSTATE_SA` = the storage account name (e.g. `stiaclabtfstateXXXXXX`)

   Neither is a secret — they're just names — but they're
   environment-specific (recreating `shared/state` gives a new storage
   account name), so they live as pipeline variables, not hardcoded in
   the YAML that's shared across every clone of this repo. They locate
   the region-less roots' state (container `tfstate`); the West US and
   Canada Central chains keep theirs in their own regions, set by the
   `stateWus*` / `stateCnc*` variables inside `azure-pipelines.yml`
   (generated by `scripts/generate-pipeline.py`).
4. **Create the owner contacts variable group**: **Pipelines → Library →
   + Variable group**, name **`vg-iaclab-contacts`**, description
   `Owner contact details for alerts and Defender for Cloud
   (terraform/shared/subscription)`. Leave **"Link secrets from an Azure
   key vault"** off: a vault lives in one region, and the
   subscription-wide root must keep working when any region is down.
   Add three variables, each marked **secret** (the padlock):
   - **`OWNER_ALERT_EMAILS`**: every alert's recipients (budget, security
     changes, log alerts, Defender for Cloud) as plain text, separated by
     commas: e.g. `you@example.com` or `a@example.com, b@example.com`
     (no brackets or quotes needed; Terraform validates each address);
   - **`SECURITY_CONTACT_PHONE`**: the number Microsoft's security team
     calls about a confirmed compromise, in international (E.164)
     format, e.g. `+14235550100` (Terraform rejects any other format);
   - **`ADMIN_IP_ADDRESS`** (stage 08c, owner 2026-10-10; widened in
     stage 08f): your PC's public IPv4 address. It is the one address,
     beside the two agent subnets, that every storage account and Key
     Vault firewall admits - tier 0 (identity, the runners, the image
     build) and every break-glass run come from your PC - and it opens
     the SQL firewall rule `allow-admin-pc` and the image build VM's SSH.
     `none` is still accepted while a firewall's default is Allow, but a
     plan that turns one to Deny **fails** without a real address, so
     your PC can't be shut out silently. Find your address at
     `https://api.ipify.org`. **When your home IP changes**, update it
     here and run the pipeline: the pools apply the new address (they
     are admitted by subnet, not by IP), and tier 0 works again.
   - **`AUDITOR_IP_ADDRESSES`** (stage 08f PR 5, owner 2026-10-13;
     optional - a missing secret counts as `none`): external auditors'
     public IPv4 addresses during an engagement, admitted on the evidence
     accounts only. `none` between engagements. Procedure:
     [compliance/README.md](../compliance/README.md), "Giving an auditor
     access".

   Leave pipeline permissions closed (not "all pipelines"): the first run
   that uses the group stops with **"This pipeline needs permission to
   access a resource"** - click **View → Permit**. Under **Security**,
   check that only the owner holds the Administrator role. The Shared
   Subscription stages and the environment stages (dev, test, prod,
   prod-dr) link this group, and each maps only the variables it uses
   into its steps (the subscription stages: the two contacts; the
   environment and shared state stages: `ADMIN_IP_ADDRESS`; the Shared
   West US and Canada Central stages: `ADMIN_IP_ADDRESS` and
   `AUDITOR_IP_ADDRESSES`); secret variables are masked in
   every log, and Terraform marks every one of these inputs `sensitive`,
   so plans show `(sensitive value)`. Why a group, not values in the repo or pipeline
   variables: one permissioned, audited place for configuration, the
   same pattern as the prod secrets group below.
5. **Create the prod secrets variable group** (roadmap R2): **Pipelines →
   Library → + Variable group**, name **`vg-iaclab-prod-secrets`**. Add one
   ordinary variable so it can be saved: `SECRETS_README` =
   `values for terraform/environments/prod-secrets.json`. Leave **"Allow
   access to all pipelines"** off. The first run that uses it stops with
   **"This pipeline needs permission to access a resource"**: click
   **View → Permit**. Application secret values go here, never into a
   vault by hand - see "Application secrets (prod)" below.
6. **Now** run it. `Validate` should go green immediately. `PlanDev`
   onward will only go green once the agent (`.\run-clean.cmd`) is
   running and listening, and Step 5's `az login` is done.

## Step 9 — Require a pull request dry run before anything merges to `main`

**Why this is a branch policy and not YAML:** `azure-pipelines.yml`
has a `pr:` keyword, but it only works for GitHub and Bitbucket
repositories — Azure Repos silently ignores it. For Azure Repos, pull
request (PR) builds come from a **build validation branch policy**.
Side effect worth knowing about up front: once a *required* policy
exists on `main`, **direct pushes to `main` are blocked** — every change
has to go through a PR.

In the UI: **Repos → Branches → `main` → ⋯ → Branch policies → Build
Validation → +**, select this pipeline, set **Path filter** (below),
**Trigger: Automatic**, **Policy requirement: Required**,
**Build expiration: Immediately when `main` is updated**.

Or from the CLI:

```powershell
az repos policy build create `
  --repository-id <repo-id> `
  --branch main `
  --build-definition-id 1 `
  --display-name "PR validation: Validate + Plan Dev" `
  --blocking true --enabled true `
  --manual-queue-only false `
  --queue-on-source-update-only false `
  --valid-duration 0 `
  --path-filter "/terraform/*;/azure-pipelines.yml;/compliance/*;/docs/*;/app/*;/scripts/*;/brand/*;!/terraform/*.md"
```

(Since the compliance program, 2026-09-28: `compliance/` and `docs/`
are included so a PR that changes only audit documents or runbooks still
gets its compliance check; Terraform READMEs stay excluded. Since
2026-10-25: `app/` (the review app, stage 07), `scripts/` and `brand/` -
an app-only pull request (PR 169) had got no dry run at all, and its
merge would have deployed nothing, because neither this filter nor the
YAML trigger listed `app/`. Both were updated together; the exclusion
stays last.)

(`az repos show --repository dw-azure-iac --query id` gives the repo
ID. `--valid-duration` has to be `0` when
`--queue-on-source-update-only` is `false`, or Azure rejects the policy.)

**The path filter uses a different syntax than the YAML one** — same
meaning, different rules:

| | YAML `trigger.paths` | Branch policy path filter |
|---|---|---|
| Leading slash | none (`terraform/**/*.tf`) | required (`/terraform/*`) — a path without `/` or a wildcard at the start is silently ignored |
| Wildcard | `**` for "any depth" | `*` already matches across `/` |
| Exclusions | separate `exclude:` list — **avoid it** (below) | `!` prefix, and order matters — filters apply left to right, so exclusions go *after* the includes they carve out of. This one works as expected. |
| Separator | YAML list | `;` |

Keep the two filters equivalent in effect. If one changes and the other
doesn't, PR dry runs and merge deploys will disagree about which changes
matter.

**Lesson learned — don't carve exclusions out of a wildcard include in
YAML.** The YAML trigger originally mirrored the policy literally:
`include: terraform/**` plus `exclude: terraform/**/*.md`. The policy
side worked (docs-only PRs #4 and #5 needed no dry run), but both
merges still started full deploy runs. Microsoft's documented rule is
that an excluded path can only be re-included by a *deeper folder* —
the YAML trigger resolves overlaps by path specificity, not by glob
matching, so the two wildcard patterns didn't combine the way they read.
The fix was to stop excluding and instead include only the file types
that matter (`*.tf`, `.terraform.lock.hcl`). Include-only filters have
no overlap to resolve. The runs were harmless (every Apply reported
0 added, 0 changed, 0 destroyed), just noisy — and each one asked for a
prod approval.

## Step 10 — Pipeline agents: Managed DevOps Pools (stage 08d)

Since stage 08d the pipeline no longer depends on this PC day to day. Its
stages run on **Managed DevOps Pools**: Azure virtual machines (Ubuntu
24.04, ARM64) that exist only while a job runs, one pool per region
(`mdp-iaclab-cicd-wus`, `mdp-iaclab-cicd-cnc`, defined in the tier-0 roots
`terraform/shared/cicd-<region>`).

| Stages | Where they run | Signed in as |
|---|---|---|
| West US chain (shared/wus, dev, test, prod) | West US's pool | `id-iaclab-pipeline-wus` |
| Canada Central chain (shared/cnc, prod-dr) | Canada Central's pool | `id-iaclab-pipeline-cnc` |
| Region-less (Validate, Detect Changes, shared/state, subscription, sqlalias, Publish Evidence, Drift Report) | West US's pool; Canada Central's on a **DR only** run | that pool's identity |
| **Tier 0** (shared/identity, shared/cicd-wus, shared/cicd-cnc) | **This PC** (`local-pc`), always | **the owner** |

Each job on a pool starts with two steps (skipped on the PC):

1. **Install the pinned toolchain** (`scripts/toolchain/install-toolchain.sh`):
   Terraform, PowerShell 7, the Azure CLI, Checkov and Node.js at the versions in
   `scripts/toolchain/versions.env`. Every download is checked against the
   SHA-256 written there, and the Azure CLI and Checkov install only the
   packages and hashes listed in `scripts/toolchain/requirements-*.txt`
   (pip's `--require-hashes` mode): a swapped or tampered file fails the
   job instead of running. No `sudo`, no system packages. A stateful agent
   reuses what it installed for up to 4 hours. (Stage 08e bakes all of
   this into our own image.)
2. **Sign in as the pipeline identity**: `az login --identity` with that
   pool's identity, and `ARM_USE_MSI` so Terraform signs in the same way.
   No secret exists anywhere: the identity is attached to the pool's VMs.

**When this PC is off** (owner, 2026-10-11): tier 0 that is only being
*checked* - the nightly drift run, a pipeline-file change, a "run all" -
is skipped with a warning ("Tier 0 not checked in this run: the owner's PC
agent is offline"), so the rest of the run isn't held up. A pull request
that changes tier-0 code still runs its tier-0 stages, and they wait for
this PC: changing who can do what needs the owner at this machine. Detect
Changes asks Azure DevOps whether the agent is online (read-only, with
the run's own token); if it can't tell, nothing is skipped. **One-time
setup** for that: **Organization settings** → **Agent pools** →
`local-pc` → **Security** → **Add** → user
`dw-azure-iac Build Service (ETSU-WATSOND4)`, role **Reader** → **Add**.
Reader can only view the pool and its agents' status. Without it the run
warns "this pipeline can't see the agent pool local-pc" and tier 0 waits
for the PC.

**Access checks** (stage 08g-1): every run has a stage in which the
pipeline identity tests its own limits - it must be *refused* every copy
of tier 0's state, must be able to read a tier-1 state file (so the test
isn't vacuous), and Azure's own list of its effective permissions must
show no role-granting and the deployer role's exclusions; and (stage 07)
it may attach no identity but the four stage 07 workload identities
(Managed Identity Operator nowhere else). A failure fails
the run; the passing runs are the audit evidence that separation of
duties holds day to day, not just on the day it was built.

**First run on a pool:** Azure DevOps asks the owner to allow the pipeline
to use each pool. The run shows "This pipeline needs permission to access
a resource"; select **View** → **Permit** (once per pool).

**Break-glass:** the run parameter **"Break-glass: run every stage on the
owner's PC agent"** sends every stage back here, signed in as the owner -
for when neither pool can run, or a firewall rule shuts them out (the PC
is admitted by `ADMIN_IP_ADDRESS`; stage 08f). Disaster Recovery drills no
longer need it: since stage 08f each region's SQL server admits its own
region's agent subnet, so the drill's login checks run on the pools. Start the agent
first (`C:\azagent\run-clean.cmd`), and **activate your PIM data roles**
first: the stages then run as you, and since stage 08g you hold no
standing data access beyond tier-0 state (docs/02-break-glass.md, "Your
data access: activate it first").

**Changing a tool version:** a PR changing `scripts/toolchain/versions.env`
(version and SHA-256, taken from the vendor's published checksums - never
from a file you downloaded) or regenerating a requirements file
(`uv pip compile --universal --python-version 3.12 --generate-hashes`).
The pipeline's `terraformVersion` and `checkovVersion` are generated from
`versions.env`, so the PC must match: see "Upgrading Terraform".

## Making changes, day to day

With the branch policy in place, every change follows this path:

```powershell
git checkout -b <short-descriptive-branch-name>
# ...edit, commit...
git push -u origin <branch-name>
az repos pr create --source-branch <branch-name> --target-branch main `
  --title "<what this changes>" --description "<why>"
```

1. **Opening the PR** automatically runs `Validate` + `PlanDev` against
   the PR's code (`ApplyDev` and everything after it are skipped — its
   condition excludes PR builds). Read `PlanDev`'s log: that's exactly
   what dev *would* change.
2. **Merging the PR** (the "Complete" button in Azure DevOps, or
   `az repos pr update --id <pr-id> --status completed`) puts the change on
   `main`, which starts the real deploy run: dev → test → prod approval
   gate.
3. **Changes that only touch docs** don't match the path filter, so the
   PR has no required build and can merge straight away — and the merge
   doesn't start a deploy either.

Treat merging a PR the same way you'd treat a deploy — because it is one.

## Application secrets (prod)

Any secret prod needs (an API key, a third-party password) must also be
usable by prod-dr in Canada Central, or a failover resumes with something
missing (owner's rule, roadmap R2). So a secret is **never typed into a
Key Vault directly**. It is entered once in Azure DevOps - not in any
Azure region - and the pipeline writes it into **both**
`kv-iaclab-prod-wus` and `kv-iaclab-prod-cnc`.

**Add a secret** (example name `payments-api-key`):

1. **Library → `vg-iaclab-prod-secrets` → + Add**: name
   `SECRET_PAYMENTS_API_KEY` (the rule: `SECRET_` + the name in upper case,
   `-` becomes `_`), the value, then click the **padlock** to make it
   secret, and **Save**.
2. **PR:** add it to `terraform/environments/prod-secrets.json`:
   `"payments-api-key": { "version": 1, "description": "Card processor API key" }`,
   run `python scripts/generate-pipeline.py` (the pipeline maps each
   declared secret by name), commit both files.
3. The PR's dry run plans prod-dr with the new secret; the merge writes it
   to both vaults (Apply Prod and Apply Prod DR need your approval).

**Rotate a secret:** change its value in the Library, then a PR raising its
`"version"` by 1. Terraform can't see the value (it's write-only), so the
version number is what tells it to rewrite it - in both vaults.

**Remove a secret:** a PR deleting it from `prod-secrets.json` (Terraform
deletes it from both vaults; soft delete keeps it recoverable for 7 days),
then delete the Library variable.

**What the pipeline checks:**
- A declared secret with no value in the Library **fails** the run before
  Terraform starts, naming the missing variable.
- After every prod and prod-dr apply, a secret found in the vault that is
  neither declared nor written by Terraform (today only
  `sql-connection-string`) raises a **warning**: it was added by hand, and
  the other region's vault won't have it.

**Where the value lives:** the Library (encrypted, masked in every log) and
the two vaults - never in Terraform state or the saved plan file. The
Terraform input is *ephemeral* and the secret is *write-only*
(`value_wo`); the plan file is a downloadable pipeline artifact, so an
ordinary "sensitive" variable would have been readable there.

**Accepted risk (owner, 2026-10-04):** PR dry runs plan prod-dr, so they
receive the values too. Anyone who can open a PR could change the pipeline
to print them. In a one-person project that is only the owner; with a
second contributor, keep secrets out of PR runs (see the risk register).

## Troubleshooting: a stage sits at "pending" forever, never starts

The very first time a pipeline uses a given agent pool, or a given
Environment (`dev`/`test`/`production`), Azure DevOps requires an
explicit one-time authorization before it'll actually run anything
there — normally this shows up as a "This pipeline needs permission to
access resources" prompt with a **Permit** button, **in the UI, on that
specific run**. If you trigger the run any other way (API, CLI, or just
miss the prompt), the stage just sits at `pending` silently — no error,
no explanation, it simply never starts.

**Fix:** open the run in the Azure DevOps UI. If a stage is stuck
pending, there should be a permission prompt visible on that stage —
click **Permit**. If you don't see one and it's still stuck, check
**Project settings → Agent pools → local-pc → Security**, and
**Pipelines → Environments → (dev/test/production) → Approvals and
checks → Pipeline permissions**, and make sure this pipeline is
authorized on each. Once granted for a given pool/environment, it's
permanent — you won't hit this again for that pool/environment unless
you delete and recreate it.

## Troubleshooting: the merge's run hasn't appeared yet

A merge to `main` usually starts its run within a minute, but it has
taken up to ~5 minutes here. **Don't queue a manual run to "help"** —
the real one still arrives, and the manual one queues behind it on the
single self-hosted agent, giving you two runs of the same commit (and
two prod approvals to deal with). Check **Pipelines → Runs** again after
a few minutes; only if nothing appears after ~20 minutes is something
actually wrong (check the agent is online first).

**From the command line, sort by queue time.** `az pipelines runs list`
(and `az pipelines build list`) sort by *finish* time by default, so a
run that's still going - which has no finish time yet - doesn't show up
in `--top N`. That made a running merge run (build 59) look missing on
2026-09-27, and a duplicate got queued (build 60, cancelled). Use:

```powershell
az pipelines runs list --top 3 --query-order QueueTimeDesc -o table
```

## Troubleshooting: "Error acquiring the state lock"

Every plan and apply takes a lock (a lease on its state file) so two runs
can't write the same state at once.

**Two runs overlapping** (for example a push to a PR while its previous
dry run is still going) is normal: every plan and apply waits up to 15
minutes for the lock (`-lock-timeout=15m`) before giving up.

**A stale lock** is different: a run that was **canceled or crashed**
mid-plan can leave its lock behind, and then every run of that root
fails, forever, with:

```
Error: Error acquiring the state lock
  ID:   00000000-0000-0000-0000-000000000009
  Path: tfstate-cnc/shared-cnc.tfstate
```

That happened on 2026-10-05: build 136 was canceled while planning
`shared/cnc`, which blocked the whole Canada Central chain (prod-dr
included) until the lock was released.

1. **Make sure it's stale:** no pipeline run is in progress
   (**Pipelines → Runs**), and the lock's "Created" time is from a run that
   has ended. Never release a lock a running job holds - that is exactly
   the write collision the lock prevents.
2. **Release it with the pipeline:** **Run pipeline** (branch `main`) →
   **Release a stale state lock - root**: the root from the error's
   `Path` (`shared-cnc.tfstate` → `shared-cnc`, `prod-dr.tfstate` →
   `prod-dr`, `bootstrap.tfstate` → `shared-state`, and so on) and **lock
   ID**: the `ID` from the error → **Run**. The release stage waits for
   your approval (production environment), then runs before anything
   else; the rest of the run proves the root plans again.
3. Only if the pipeline itself can't run (Azure DevOps down): from the PC,
   `terraform init` the root against its state home (see
   `terraform/shared/README.md`, "Changing any of them"), then
   `terraform force-unlock <ID>` - a break-glass action, owner's decision.

A plan never writes state, so releasing a plan's stale lock loses
nothing. A stale lock from an **apply** may mean the apply stopped
partway: release it, then read the next run's plan carefully before
approving anything (see the next section).

## Troubleshooting: an Apply fails partway through

Terraform is not all-or-nothing. If an Apply creates 9 of 10 resources
and the 10th fails, the 9 **stay created** and are recorded in that
environment's state; only the failed one is missing. Every later stage
is skipped automatically (each stage requires the previous one to
succeed), so the failure never reaches the next environment. Fix the
cause, merge the fix through a PR (pull request), and the next run's
plan picks up exactly where the failed one stopped — e.g. "1 to add".

**The trap: a resource that exists in Azure but not in state.** If Azure
got far enough to create the resource before reporting the failure (it
shows up in the portal with provisioning state `Failed`), Terraform
never recorded it. The next apply tries to create it again and fails
with *"a resource with the ID ... already exists - to be managed via
Terraform this resource needs to be imported"*. Two ways out:

- **Delete the leftover** in Azure (portal or `az ... delete`) and let the
  next apply recreate it. Right choice when it's a broken, empty
  configuration object — this is what we did for stage 04's failed flow
  log.
- **Import it** with an `import { to = <address>  id = "<azure id>" }` block
  in the environment's `main.tf`, so Terraform adopts the existing
  resource instead of creating it. Right choice when the resource holds
  data or is healthy and you want to keep it.

Real example (stage 04, build 18): both VNet (Virtual Network) flow logs
were created in parallel, and the shared Network Watcher failed one with
a bare `InternalServerError`. Fix: create them one at a time (see
`terraform/modules/monitoring/main.tf`).

**Another real example (West US migration, build 26):** replacing a
whole environment destroyed many networking resources at once, and
Azure rejected one with `409 AnotherOperationInProgress` — Terraform
had sent several changes to the *same VNet* in parallel, and Azure's
networking service accepts only one at a time per VNet. Nothing was
wrong with the code; it's a timing collision, so a fresh run usually
gets past it (the new plan picks up where the failed one stopped).
For a large teardown or region move where it keeps recurring, add
`-parallelism=1` to the `terraform apply` steps in
`azure-pipelines.yml` for that one change (one resource at a time —
slower, but the collision becomes impossible), then take it back out.
Terraform's default is 10.

**A third real example (stage 05, build 40): a setting only Azure can
reject.** The plan and the PR dry run both passed, but creating
`sqldb-iaclab-dev-wus` failed with *"Only default value for auto pause
delay is allowed for Free Limit database with auto pause exhaustion
behavior"* - the free offer accepts only the default 60-minute idle
wait, and the code asked for 15. A plan checks the code's shape, not
every rule the Azure service enforces, so some mistakes only surface at
apply time - which is exactly why dev applies first. The server,
firewall rules and auditing had been created and stayed; Azure left no
half-built database behind, so the fix PR (#18) planned just "2 to add".

## Running only the Disaster Recovery stages (West US outage)

A PR that changes only `terraform/environments/prod-dr/` already runs
only the Canada Central chain, so during a West US outage the normal PR
path works. To force a run without a new commit:

1. **Pipelines → the pipeline → Run pipeline** (branch `main`).
2. Tick **"DR only: Canada Central + SQL alias chains (West US outage)"**.
3. Run. Only Validate, Detect Changes, Shared Canada Central, Prod DR
   and Shared SQL Alias run; approve the applies as usual.

The full outage runbooks (West US, Canada Central, North Central US, and
Azure DevOps itself) are in [docs/02-break-glass.md](02-break-glass.md).

## Nightly drift detection

Every night at **07:00 UTC** (midnight Pacific daylight time, 11 PM
standard time) the pipeline runs on its own schedule (`schedules:` in
`azure-pipelines.yml`) and checks that Azure still matches the code:

- **Every chain is planned, nothing is applied.** Detect Changes treats a
  scheduled run like *runAll*, and every Apply stage and Publish Evidence
  skip themselves when the run's reason is "Schedule" - so no approval
  ever appears at night. `regions-down.txt` still applies.
- **Any plan with changes is drift.** `main` is always what's deployed, so
  a plan that wants to change something means Azure was changed outside
  Terraform (portal, CLI) or something was deleted under it.
- **The Drift Report stage** lists every root as `no drift` or `DRIFT`, and
  fails the run if anything drifted or a plan couldn't run. In each
  drifted root's Plan stage, the step *"Drift: what differs from the
  code?"* names the resources: `Changed outside Terraform: <address>` and
  `Plan would <action>: <address>`.
- **Two checks Terraform's plans can't make**, as jobs of the same stage:
  *"State replicas match their home"* (every state file's two copies have
  its hash, ADR-0013) and *"Legal holds match the register"* (stage 07:
  every live matter's container carries exactly the hold its
  `<env>-matters.json` says - a hold is an action, which no plan reads
  back; `scripts/Sync-MatterDocuments.ps1 -Mode CheckHolds`), and
  *"Closed matters are gone"* (every disposed matter's container deleted,
  encryption scope disabled and key deleted; `-Mode CheckDisposed`), and
  *"Our policy findings are fixed or exempted"* (owner, 2026-10-21): any
  non-compliant result of our `pa-iaclab-*` audit assignments - what the
  compliance site counts - fails the run. Fix the resource, or exempt it
  with a stated reason by PR (`terraform/shared/subscription/exemptions.tf`),
  and *"SQL firewall rules are only Terraform's"* (IR-2026-001, owner
  2026-10-22): every firewall rule on every SQL server must be one Terraform
  makes (`allow-admin-pc`) - a plan can't see a rule someone added in the
  portal. Names only, never an address.
- **This PC is the agent.** If it's off at 07:00 UTC, the run waits in the
  queue and starts when the agent is back.

**When a drift run fails:**

1. Open the run, read the Drift Report, then the drift step of each
   drifted root.
2. Find out who changed it and when: the Activity Log, kept 365 days in
   `log-iaclab-platform-wus` (portal: the workspace -> Logs):
   `AzureActivity | where _ResourceId contains "<resource name>" | order by TimeGenerated desc`
3. Decide:
   - **The change should stay:** write it into the Terraform code in a PR.
     The next plan shows no changes.
   - **The change should go:** queue the pipeline by hand with *Run all
     chains* ticked. The plan shows Terraform putting it back; approve
     the apply as usual.
4. The next night's run should be green.

**Getting an email when it fails:** a scheduled run isn't "requested by"
anyone, so Azure DevOps' default notifications may not email you. To be
sure: your profile picture -> *Notification settings* -> *New
subscription* -> *Build* -> *A build fails*, filtered to this pipeline.
(Set up 2026-10-14 - the owner's subscription is enabled and emails every
failed run, scheduled ones included; GAP-CA-NOTIFY.)

**Turning it off or moving it:** change the `cron` line in
`scripts/generate-pipeline.py` (UTC, minute hour day month weekday) by PR.
A pipeline whose triggers are overridden in the web UI ignores YAML
schedules - leave the UI triggers on "YAML".
## IaC security scanning

Validate runs **Checkov** (an open-source static scanner for Terraform)
over every root and module, before anything reaches Azure. It flags
insecure settings - a storage account that allows anonymous access, a
database without auditing, and hundreds more.

- **Version:** pinned by the pipeline variable `checkovVersion`
  (`scripts/generate-pipeline.py`), from PyPI, chosen at least a week
  after its release. The first run of a version installs it into the
  agent's tools folder (a Python virtual environment, about 260 MB, about
  a minute); later runs reuse it (about 12 seconds). It reads only the
  `.tf` files: no external modules are downloaded and nothing is sent to
  the vendor.
- **Any finding fails the PR.** Each one is either **fixed**, or
  **accepted** with a comment inside that resource:
  `#checkov:skip=<CHECK_ID>:<why this is acceptable>`. The reason is
  reviewed in the PR like any other line, and a *new* resource of the
  same type is still checked.
- **Run it locally** before pushing (optional; same version):
  `python -m venv .ckv` then `.ckv\Scripts\python -m pip install checkov==<checkovVersion>`
  then `.ckv\Scripts\python -m checkov.main -d terraform --framework terraform --skip-download --compact --quiet`.
- **Upgrading:** a PR changing `checkovVersion`. New versions add checks,
  so expect to triage a few new findings in that PR.

## Changing the pipeline itself

`azure-pipelines.yml` is **generated** by `scripts/generate-pipeline.py`
(Python 3, standard library only): the file is long and repetitive (a
Plan/Apply pair per Terraform root), so it's never edited by hand. To
change the pipeline, change the script, then:

```powershell
python scripts/generate-pipeline.py          # rewrites azure-pipelines.yml
python scripts/generate-pipeline.py --check  # what Validate runs: exit 1 if they disagree
```

Commit both files in the same PR. Validate runs `--check`, so a hand edit
to the YAML, or a script change that wasn't regenerated, fails the PR.

Validate also runs **`python scripts/check-dr-parity.py`** (roadmap R2):
`terraform/environments/prod` and `terraform/environments/prod-dr` must be
the same build - same provider settings, modules, module arguments,
variables and outputs - so the DR region can take over with nothing
missing. A change to one without the other fails the PR, naming what
differs. The intended differences (the region, prod-dr's network ranges,
the database restore wiring, each side's own DR switches) are listed in
the script's `ALLOWED` table, each with its reason; adding one is a
reviewed line of a PR. Run it locally the same way before pushing.

Validate also parses **every inline PowerShell step** in the pipeline file
(`pwsh -NoProfile -File scripts/check-pipeline-pwsh.ps1`) with PowerShell's
own parser, so a syntax error fails the pull request instead of the step
itself, mid-deploy. It was added after deploy #20261027.9, where
`"...stored in $account: the app..."` - PowerShell reads `$account:` as a
scope-qualified name, like `$env:` - stopped Publish Evidence's public
upload; write `${account}:` instead. Parse only: nothing runs.

## Operating the pipeline from the command line

Useful once you don't want to click through the UI for every run:

```powershell
az extension add --name azure-devops
az devops configure --defaults organization=https://dev.azure.com/ETSU-WATSOND4 project=dw-azure-iac

# Trigger a run on main
az pipelines run --id 1 --branch main

# Newest runs, including ones still running (the default order hides them)
az pipelines runs list --top 3 --query-order QueueTimeDesc -o table

# Check a run's stage-level status (replace <buildId> with the id printed above)
az devops invoke --area build --resource timeline --route-parameters project=dw-azure-iac buildId=<buildId> --org https://dev.azure.com/ETSU-WATSOND4 --query "records[?type=='Stage'].{name:name, state:state, result:result}" -o table
```

Approving the `production` gate still has to happen in the UI —
deliberately not scripted, same reasoning as the approval gate itself.

---

## Upgrading Terraform

The pools install the Terraform version in
`scripts/toolchain/versions.env` (stage 08d); the PC runs whatever
`terraform.exe` is first on its PATH (installed with winget). **Validate
fails the whole run** if the agent's Terraform isn't the version in the
pipeline variable `terraformVersion` (generated from `versions.env`). The version only changes on purpose: a newer
Terraform writes its version into every state file it applies, and
older versions may then refuse that state.

1. Check the release notes for breaking changes
   (https://github.com/hashicorp/terraform/releases).
2. On the PC, when the pipeline is idle: `winget upgrade --id
   Hashicorp.Terraform --exact`. The winget catalog can lag HashiCorp's
   release by days (1.16.4, released 2026-09-23, reached winget between
   2026-09-28 and 2026-10-04: about 1-2 weeks) - wait for it rather than
   mixing install methods.
   **Then restart the agent**: close its window and start
   `C:\azagent\run-clean.cmd` again (from Explorer or a fresh `cmd`
   window, never `pwsh`). The agent keeps the PATH it started with, and
   winget may change where `terraform.exe` lives: the 1.16.4 upgrade
   (2026-10-04) removed the `WinGet\Links\terraform.exe` alias and added
   the package folder to the user PATH instead, so until a restart the
   agent found no `terraform` at all. Check with `where terraform` in a
   fresh `cmd` window.
3. Open a PR changing `TERRAFORM_VERSION` and `TERRAFORM_SHA256` in
   `scripts/toolchain/versions.env` (the hash for `linux_arm64` from
   HashiCorp's `SHA256SUMS` file), regenerate the pipeline, and re-lock the
   providers if needed. Until the PC matches, its tier-0 runs fail at
   Validate - by design.
4. Merge. The pipeline file changed, so every chain plans with the new
   version; expect "No changes" everywhere (no approvals needed).

## Troubleshooting: every self-hosted step fails immediately with a PowerShell module error

Symptom, in the failed step's log — regardless of whether the step is
`pwsh:` or `script:` (cmd.exe), since **every** Windows agent task type
is internally wrapped in a PowerShell-hosted SDK (`VstsTaskSdk`), not
just tasks you write in PowerShell yourself:

```
Error in TypeData "System.Security.AccessControl.ObjectSecurity": The member AuditToString is already present.
...
The 'ConvertTo-SecureString' command was found in the module 'Microsoft.PowerShell.Security',
but the module could not be loaded.
```

**Root cause:** the agent (`Agent.Listener.exe` / `run.cmd`) was started
from inside a **PowerShell 7** (`pwsh`) window. PS7 always prepends its
own module paths (`C:\Program Files\PowerShell\7\Modules`, plus any
user-level ones) to its *in-memory* `$env:PSModulePath` at startup — but
never writes that back to the registry. Since `run.cmd` is a `.cmd` file,
launching it spawns a child `cmd.exe` that inherits PS7's live,
PS7-polluted environment. That inherited `PSModulePath` then flows down
through `Agent.Listener.exe` → `Agent.Worker.exe` → every task's spawned
**Windows PowerShell 5.1** process (5.1 is what the agent's task SDK
actually uses internally, regardless of what task type you picked).
5.1 then scans PS7's module folder too, finds PS7's copy of
`Microsoft.PowerShell.Security` (which ships its own `Security.types.ps1xml`),
and gets a duplicate-type-registration conflict against its own built-in
copy of the same type extensions. Confirmed via a Process Monitor trace
of a live failing run, which showed the process loading
`C:\Program Files\PowerShell\7\Modules\Microsoft.PowerShell.Security\Security.types.ps1xml`
from inside a `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe`
process.

This is why it never reproduced manually — every manual test spawned
`powershell.exe` directly, or from a genuinely fresh `cmd.exe`, never
through a `pwsh` parent.

**Fix:** always start the agent via `C:\azagent\run-clean.cmd`, never
`run.cmd` directly, and never from inside a `pwsh` window. `run-clean.cmd`
explicitly resets `PSModulePath` to the clean Windows PowerShell 5.1
default before calling `run.cmd`, so it's correct no matter which shell
launched it:

```powershell
cd C:\azagent
.\run-clean.cmd
```

## Checkpoint

- Why does this setup have no Azure DevOps *service connection* at all?
- If the agent's `az login` session expires, which pipeline stage fails
  first, and what does the error look like?
- Why does `Validate` run on a different agent than the `Plan`/`Apply` stages?
- Why does a pull request only ever reach `PlanDev`, never `ApplyDev`?
- If you created `production`'s approval check *after* the pipeline's
  first run instead of before, what would have gone wrong?
- What would have to change to make `ApplyProd` run without you present
  at your PC? (See the Managed Identity VM note in the README.)
