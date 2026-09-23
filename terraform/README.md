# Terraform

| Folder | Run by | State | Purpose |
|--------|--------|-------|---------|
| `bootstrap/` | you, manually, once | local (gitignored) | Creates the storage account that everything else's remote state lives in. See [bootstrap/README.md](bootstrap/README.md). |
| `environment/` | the CI/CD pipeline (`azure-pipelines.yml`), or you locally while iterating | remote, in the storage account `bootstrap/` created | The actual lab environment. Starts as a single resource group; grows in later stages. |

All resources across both live in **North Central US** (`northcentralus`).

## Working on `environment/` locally

Same backend the pipeline uses — initialize it the same way, with the
values from `bootstrap`'s outputs:

```powershell
cd terraform/environment
terraform init `
  -backend-config="resource_group_name=<...>" `
  -backend-config="storage_account_name=<...>" `
  -backend-config="container_name=tfstate" `
  -backend-config="key=environment.tfstate"
terraform plan
```

Since this uses the same remote state the pipeline does, a `plan` you run
locally and a `plan` the pipeline runs will agree — there's exactly one
source of truth for what's actually deployed.
