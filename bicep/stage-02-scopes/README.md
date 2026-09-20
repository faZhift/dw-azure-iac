# Stage 02 — Scopes, and owning the resource group

**Goal:** stop assuming infrastructure exists. This template creates the resource
group *and* what goes in it, which means deploying at two scopes at once.

## Run it

```powershell
bicep build bicep/stage-02-scopes/main.bicep --stdout > $null
bicep lint bicep/stage-02-scopes/main.bicep
```

## The four scopes

Every ARM deployment targets exactly one scope, declared at the top of the file:

```bicep
targetScope = 'subscription'
```

| Scope | Declared as | Typical contents |
|-------|-------------|------------------|
| Tenant | `'tenant'` | Management groups, tenant-wide policy |
| Management group | `'managementGroup'` | Subscriptions, policy assignments, RBAC at scale |
| Subscription | `'subscription'` | **Resource groups**, subscription-level policy and RBAC |
| Resource group | `'resourceGroup'` | Almost everything else — the default if you omit the line |

A resource group is a *subscription-level* resource. That is the whole reason
this template moves up a scope: you cannot create the container from inside it.

## Crossing scopes requires a module

This is the constraint that surprises people:

> A template can only declare resources **at its own target scope.**

So a subscription-scoped template cannot contain a `Microsoft.Storage/storageAccounts`
resource. It has to hand the work to a module and tell it where to run:

```bicep
module storage 'modules/storage.bicep' = {
  name: 'deploy-storage-${environment}'
  scope: rg          // <- the cross-scope hop
  params: { ... }
}
```

Note what `modules/storage.bicep` does *not* contain: any knowledge of which
resource group it lands in. It declares `targetScope = 'resourceGroup'` and
stops there. The caller decides which resource group via `scope:`. That
separation is what makes a module reusable across environments.

### `scope: rg` works because of the symbolic reference

`rg` is the symbolic name of the resource group declared just above. Referencing
it here does two things at once: it sets the module's scope, *and* it creates an
implicit dependency, so ARM knows to create the group before deploying into it.
You almost never need `dependsOn` in Bicep — symbolic references generate the
dependency graph for you.

## The module `name` property

```bicep
name: 'deploy-storage-${environment}'
```

This is not the resource name. It is the name of the **nested deployment**, which
shows up in the portal under the resource group's *Deployments* blade and in
`az deployment operation` output. Two rules:

- Maximum 64 characters.
- Must be unique within a single deployment — two modules with the same `name`
  is an error.

When you are debugging a failed deployment, these names are how you find which
part failed. Name them for the reader.

## Module outputs bubble up

```bicep
output storageAccountName string = storage.outputs.storageAccountName
```

A module's outputs are reached with `.outputs.<name>`. This is how a generated
name computed deep in a module becomes available to a pipeline step at the top.

> **Never output a secret.** Deployment outputs are stored in the deployment
> history in plain text, readable by anyone with Reader on the scope. Output the
> Key Vault secret's *URI*, never its value. Stage 05 covers the right pattern.

## Location means two different things here

```powershell
az deployment sub create --location eastus --template-file ...
```

At subscription scope, `--location` is where the **deployment metadata record**
is stored. It is not where your resources go — that is the `location` parameter
inside the template. They are usually the same region, and they do not have to be.

Resource-group-scoped deployments don't need `--location` at all, because the
group already has one. That asymmetry is a common first stumble.

## Deploying it, when you have a subscription

Preview first, always:

```powershell
az deployment sub what-if `
  --location eastus `
  --template-file bicep/stage-02-scopes/main.bicep `
  --parameters bicep/stage-02-scopes/main.bicepparam
```

`what-if` is the first check in this project that catches what compilation
cannot: name collisions, policy denials, missing RBAC, quota. Read its output
before every `create`.

Then:

```powershell
az deployment sub create `
  --location eastus `
  --template-file bicep/stage-02-scopes/main.bicep `
  --parameters bicep/stage-02-scopes/main.bicepparam
```

Tear down when finished — the whole point of owning the resource group is that
deleting it removes everything inside:

```powershell
az group delete --name rg-iaclab-dev-eastus --yes --no-wait
```

## Incremental mode, and what Bicep will not do for you

ARM deployments default to **incremental** mode. Consequence:

> Deleting a resource from your template does **not** delete it from Azure.

The template describes what should exist, not what should *only* exist. Resources
you remove are simply no longer managed — they keep running, and keep billing.

This is the single largest behavioural difference from Terraform, which tracks
state and will plan a destroy. It is also why the `managedBy: 'bicep'` tag from
stage 01 earns its place. Track 2 makes the contrast concrete.

(There is a `--mode Complete` that does delete, at resource-group scope only. It
is as dangerous as it sounds and is not a default for good reason.)

## What's still wrong

- **One module, one file, no reuse yet.** The real decomposition lesson — when to
  split, how modules compose, shared naming conventions — is stage 03.
- **`environment` still doesn't change behaviour.** Prod gets dev's SKU unless
  the caller remembers. Stage 07.

## Checkpoint

- Why can't a subscription-scoped template declare a storage account directly?
- What does `scope:` on a module do, besides set the scope?
- What happens in Azure when you delete a resource block from your template?
- Why should a module's outputs never contain a connection string?

---

Next: stage 03 — modules and decomposition.
