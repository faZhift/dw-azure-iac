# 00 — Tooling setup

Nothing Azure-related is installed on this machine yet. This page gets you to a
working offline toolchain.

## Install

Run from an **elevated** PowerShell 7 prompt (winget is already available):

```powershell
winget install --exact --id Microsoft.AzureCLI --accept-package-agreements --accept-source-agreements
winget install --exact --id Microsoft.Bicep   --accept-package-agreements --accept-source-agreements
winget install --exact --id Hashicorp.Terraform --accept-package-agreements --accept-source-agreements
```

Close and reopen your terminal afterwards so `PATH` picks them up, then verify:

```powershell
az version
bicep --version
terraform version
```

### Why the standalone Bicep CLI and not `az bicep install`?

`az bicep install` puts Bicep inside the Azure CLI's private folder, reachable
only as `az bicep build`. The standalone CLI gives you a plain `bicep` command,
which is what the VS Code extension, pre-commit hooks and CI all expect. Having
both is fine and common — just be aware they are separate binaries that can
drift in version.

## VS Code

Open the folder in VS Code and accept the recommended extensions
(`.vscode/extensions.json`). The Bicep extension is the single biggest quality-
of-life win here: it gives you resource-type IntelliSense, so you discover
available properties by typing rather than by searching docs.

## Verify the toolchain offline

```powershell
./scripts/validate.ps1
```

This compiles and lints every Bicep file in the repo. It touches no cloud
resources and needs no credentials — if it passes, your syntax and resource
schemas are correct.

## What you still can't do yet

Compiling proves a template is *well-formed*. It does not prove Azure will
*accept* it — quota, naming collisions, policy and RBAC only surface at deploy
time. That gap is exactly what `az deployment what-if` closes, and it needs a
real subscription. We reach it in stage 02.
