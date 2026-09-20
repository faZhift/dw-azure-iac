# Stage 01 — Parameters, variables, and names that work

**Goal:** turn a template that deploys once into a template that deploys to any
environment, by any person, any number of times.

## Run it

```powershell
bicep build bicep/stage-01-parameters/main.bicep --outfile bicep/stage-01-parameters/main.json
bicep lint bicep/stage-01-parameters/main.bicep
```

## `param` vs `var` — the actual distinction

Not "one changes and one doesn't". The real line is **who decides**:

- **`param`** — the caller decides. It is part of the template's public contract.
- **`var`** — the template decides, from parameters and functions. Callers cannot
  override it, and changing one is not a breaking change.

Practical consequence: the storage account *name* is a variable, not a parameter.
Callers say what workload and environment they want; the template owns how those
become a legal, unique name. That naming rule now lives in exactly one place.

## Decorators do validation your editor can see

```bicep
@minLength(3)
@maxLength(10)
param workloadName string = 'iaclab'
```

`@allowed`, `@minLength`/`@maxLength`, `@minValue`/`@maxValue`, and `@description`
are enforced **before** the deployment starts — by the editor as you type, and by
ARM at submission. The alternative is finding out from a deployment failure several
minutes in. Move every failure as early as you can.

`@description` is not a comment. It survives into the compiled ARM JSON and shows
up in tooling, so it is documentation your consumers actually receive.

## The naming problem, solved

Storage account names are globally unique across every Azure tenant on earth,
3–24 characters, lowercase alphanumeric only. The pattern used here:

```bicep
var nameSuffix = take(uniqueString(resourceGroup().id), 6)
var storageAccountName = toLower('st${workloadName}${environment}${nameSuffix}')
```

`uniqueString()` is a **deterministic hash**, not a random value. The same inputs
always produce the same 13-character result. This is the property that makes it
usable in IaC at all: redeploying does not rename your resources and destroy them.

Choosing `resourceGroup().id` as the seed means the name is stable for a given
resource group but differs across subscriptions and environments — which is
exactly the uniqueness boundary you want.

The length budget is deliberate and tight:

```
'st' (2) + workloadName (<=10) + environment (<=4) + suffix (6) = 22 <= 24
```

That is why `workloadName` is capped at 10. Remove the cap and the template
compiles fine, then fails at deploy for long inputs. Budget your name lengths on
purpose.

> `take(...)` truncating a hash to 6 characters trades some collision resistance
> for fitting in the limit. For a lab this is fine. For a large estate, prefer
> shorter prefixes over shorter hashes.

## Parameter files

`main.bicepparam` is the modern replacement for ARM's JSON parameter files:

```bicep
using './main.bicep'

param environment = 'dev'
```

The `using` statement is what makes it typed — your editor validates parameter
names and values against the template it points at. JSON parameter files cannot
do this. Deploy with `--parameters main.bicepparam`.

In stage 07 this becomes one file per environment, which is how a single template
serves dev, test and prod without branching logic.

## Tags

```bicep
var commonTags = {
  workload: workloadName
  environment: environment
  managedBy: 'bicep'
}
```

`managedBy: 'bicep'` matters more than it looks. In a real subscription, the
question "is this resource safe to delete, or will something recreate it?" gets
asked constantly. Tagging IaC-managed resources answers it without archaeology.

## What's still wrong

- **Nothing creates the resource group.** This template assumes one exists. Real
  IaC owns the resource group too — that needs a different `targetScope`, which
  is stage 02.
- **Everything is in one file.** Fine at 80 lines, unmanageable at 800. Stage 03.
- **`environment` drives naming but not behaviour.** Prod gets the same SKU as
  dev unless the caller remembers to change it. Stage 07 fixes that with
  conditions.

## Checkpoint

- Why is the storage account name a `var` and not a `param`?
- Why is `uniqueString()` safe to use in a resource name, when `newGuid()` is not?
- What does `using` give you that a JSON parameter file cannot?

---

Next: stage 02 — scopes and creating the resource group itself.
