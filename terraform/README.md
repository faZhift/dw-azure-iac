# Terraform

| Folder | Run by | State | Purpose |
|--------|--------|-------|---------|
| `bootstrap/` | you, manually, once | local (gitignored) | Creates the storage account all remote state (including this folder's own bootstrap problem aside) lives in. See [bootstrap/README.md](bootstrap/README.md). |
| `modules/workload/` | nobody directly | none | The actual resource definitions. Has no backend and no provider block - both are inherited from whichever environment calls it. This is what makes dev/test/prod structurally identical instead of three hand-maintained copies. |
| `environments/dev/`, `environments/test/`, `environments/prod/` | the CI/CD pipeline, or you locally while iterating | remote, one state file per environment, same storage account | Thin wrappers: each just calls `modules/workload` with its own `environment` value. All three live in North Central US. |

## The promotion model

One branch (`main`) is the single source of truth - there are no
`dev`/`test`/`prod` git branches. Environments are folders and separate
state files, not separate histories. Why this matters: it guarantees the
exact commit that got planned and applied to `test` is what reaches
`prod`, never a re-merged or re-planned copy that could have quietly
drifted.

```
PR opened  → Validate + Plan Dev run as checks (dry run, nothing applied)
PR merged  → Validate → Plan Dev → Apply Dev → Plan Test → Apply Test
             → Plan Prod → Apply Prod (paused for manual approval)
```

`main` only accepts changes through pull requests (PRs) — a required
build-validation branch policy blocks direct pushes, and is what runs
the PR dry run. See [docs/01-cicd-setup.md](../docs/01-cicd-setup.md)
Step 9 and "Making changes, day to day."

Every `Apply` is preceded by its own `Plan` immediately before it in the
same run - see [azure-pipelines.yml](../azure-pipelines.yml). `dev` and
`test` apply automatically; `prod` pauses for a human to click approve
(configured as a check on the `production` Environment in Azure DevOps,
not in the YAML itself - see [docs/01-cicd-setup.md](../docs/01-cicd-setup.md)).

## Working on an environment locally

Same backend the pipeline uses for that environment - initialize it the
same way, with `bootstrap`'s outputs and that environment's own state key:

```powershell
cd terraform/environments/dev
terraform init `
  -backend-config="resource_group_name=<...>" `
  -backend-config="storage_account_name=<...>" `
  -backend-config="container_name=tfstate" `
  -backend-config="key=dev.tfstate"
terraform plan
```

Since this uses the same remote state the pipeline does, a `plan` you run
locally and a `plan` the pipeline runs will agree - there's exactly one
source of truth for what's actually deployed. Swap `dev` for `test`/`prod`
(and the matching `key=`) to work against those instead.

Current bootstrap values (from `terraform/bootstrap`'s last `apply`):
`resource_group_name=rg-iaclab-tfstate`, `storage_account_name=stiaclabtfstated4zp8b`,
`container_name=tfstate`.

## Tearing an environment down

Nothing here destroys resources automatically - not on a schedule, not
after some idle period. An environment exists until someone deliberately
destroys it. To do that, initialize it as above, then:

```powershell
terraform destroy
```

This is manual and deliberate on purpose, same reasoning as the `prod`
approval gate - destruction should never happen silently. Right now this
only costs a `terraform plan`'s worth of API calls either way, since the
only thing each environment contains so far is an empty resource group
(free on its own). That changes once real workload resources land in
`modules/workload` - at that point, an idle `dev`/`test` left running
between sessions starts actually costing (student) credit.
