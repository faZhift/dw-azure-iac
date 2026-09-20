# Stage 00 — Your first template

**Goal:** understand what a Bicep file actually *is*, and what it turns into.

## Run it

```powershell
bicep build bicep/stage-00-first-template/main.bicep --outfile bicep/stage-00-first-template/main.json
```

Open `main.json`. That ARM template is what Azure actually receives — Bicep is a
transpiler, not a runtime. Roughly 20 lines of Bicep become ~40 lines of JSON,
and the gap only widens as templates grow. This is the entire value proposition.

> `main.json` is gitignored. Build it to look at it, then forget it exists.

## Reading the resource declaration

```bicep
resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
```

| Part | Meaning |
|------|---------|
| `storage` | A *symbolic name* — local to this file only. Never appears in Azure. You reference the resource elsewhere in the template with it. |
| `Microsoft.Storage` | The **resource provider**. Every Azure service belongs to one. |
| `storageAccounts` | The resource **type** within that provider. |
| `@2023-05-01` | The **API version**. Pinned, not floating. |

### Why the API version is pinned and why that matters

Every Azure resource type is versioned, and each version has a different set of
valid properties. Pinning means your template keeps producing the same result
next year. The cost is that new features are invisible until you deliberately
bump the version — this is a trade you want, but it does mean API versions are
a maintenance item, not a write-once detail.

## What's wrong with this template

Three things, and each one is a stage-01 topic:

1. **The name is hardcoded.** Storage account names are globally unique across
   all of Azure, 3–24 characters, lowercase letters and digits only. `stiaclab00devfazhi`
   is almost certainly taken, or will be. You cannot deploy this file twice, to
   two environments, or as two people.
2. **The location is hardcoded.** It ignores where the resource group actually
   lives, which is both a latency and a data-residency problem.
3. **Nothing is validated.** Pass a 40-character name and you learn about it
   from Azure, slowly, at deploy time, rather than from your editor instantly.

## The security defaults, deliberately

Three properties here are not defaults — Azure would let you omit them:

- `minimumTlsVersion: 'TLS1_2'` — refuses older TLS.
- `supportsHttpsTrafficOnly: true` — refuses plain HTTP.
- `allowBlobPublicAccess: false` — blocks anonymous container access, the single
  most common cause of public Azure data leaks.

Setting these explicitly in IaC, rather than fixing them in the portal later, is
most of what "secure by default" means in practice.

## Checkpoint

You should be able to answer:

- What does `bicep build` produce, and who consumes it?
- What is the difference between a symbolic name and a resource name?
- Why can't this template be deployed to two environments as written?

---

Next: [stage 01 — parameters](../stage-01-parameters/)
