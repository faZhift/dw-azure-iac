# Bootstrap — the remote state backend

Terraform's remote state (the `azurerm` backend) is itself an Azure
resource group + storage account + blob container. You can't store the
state of that storage account inside itself before it exists — the
classic chicken-and-egg problem every real Terraform setup hits once.

The resolution here is the standard one: this one config keeps **local**
state (a `terraform.tfstate` file on disk, gitignored) and is run
**manually, once, by a human** — never from the pipeline. Everything
built after this point uses the remote backend this creates.

## Run it

From this directory, using your already-authenticated `az login` session:

```powershell
terraform init
terraform plan
terraform apply
```

## After `apply`

Copy the three outputs — you'll need them in two places:

1. `terraform/environment/backend.tf` uses a deliberately empty
   `backend "azurerm" {}` block (Terraform doesn't allow variables inside
   a backend block, only literals or values supplied at `init` time).
   Initialize it with:

   ```powershell
   cd ../environment
   terraform init `
     -backend-config="resource_group_name=<resource_group_name output>" `
     -backend-config="storage_account_name=<storage_account_name output>" `
     -backend-config="container_name=<container_name output>" `
     -backend-config="key=environment.tfstate"
   ```

2. The Azure DevOps pipeline needs the same two values as pipeline
   variables (`TFSTATE_RG`, `TFSTATE_SA`) so its own `terraform init` in
   `azure-pipelines.yml` can find the same backend: **Pipelines → your
   pipeline → Edit → Variables**.

## Why this doesn't get its own remote state

If it did, you'd need somewhere to store *that* state, and so on forever.
The chain has to bottom out somewhere in a manual, human-run step — this
is that step. It runs rarely (once per environment you ever create), so
the operational cost of "state lives on this laptop" is low — but back up
`terraform.tfstate` (e.g. copy it out of the repo somewhere safe) anyway.
Losing it doesn't destroy the real resources, but Terraform forgets they
exist; recovery means `terraform import`ing the resource group, storage
account, and container back in by hand, not starting over.
