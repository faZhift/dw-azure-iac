# Track 2 — Terraform

Not started yet. This track begins after Bicep stage 03, once the Azure resource
model itself is familiar — learning Terraform's state and provider model at the
same time as Azure's resource model means debugging two unknowns at once.

When we get here, we rebuild stages 02–07 in HCL to surface what Bicep hides:

- **State.** Bicep has none; Azure Resource Manager *is* the state. Terraform
  keeps its own file, and most real Terraform problems are state problems.
- **Providers and versions.** Explicit, lockfile-pinned, downloaded at `init`.
- **`plan` as a first-class artifact.** Bicep's nearest equivalent, `what-if`,
  is a diagnostic; a Terraform plan can be saved and applied verbatim.
- **`import`.** Adopting resources that already exist — a real and constant task.
- **Remote state** in an Azure Storage backend, with locking.
