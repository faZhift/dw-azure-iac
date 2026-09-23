# 00 — Tooling setup

## Install

Run from an **elevated** PowerShell 7 prompt (winget is already available):

```powershell
winget install --exact --id Microsoft.AzureCLI --accept-package-agreements --accept-source-agreements
winget install --exact --id Hashicorp.Terraform --accept-package-agreements --accept-source-agreements
```

Close and reopen your terminal afterwards so `PATH` picks them up, then verify:

```powershell
az version
terraform version
```

Bicep is intentionally not installed here — this project is Terraform-only.

## VS Code

Open the folder in VS Code and accept the recommended extensions
(`.vscode/extensions.json`): the HashiCorp Terraform extension for HCL
IntelliSense, the Azure CLI extension, and EditorConfig.

## If `az login` fails with a certificate error

Symptom:

```
SSLError(SSLCertVerificationError(1, '[SSL: CERTIFICATE_VERIFY_FAILED]
certificate verify failed: unable to get local issuer certificate ...'))
```

but `curl` to the same URL, or a browser, works fine.

**Cause:** antivirus software that does HTTPS inspection (AVG, Avast, Kaspersky,
ESET, and others all do this) terminates the real TLS connection and
re-signs it with its own root certificate. Windows trusts that certificate
because the antivirus installer added it to the Windows certificate store.
`curl` and browsers use the Windows store, so they're unaffected. Azure
CLI is a Python application and uses Python's own bundled CA list
(`certifi`), which knows nothing about a certificate your antivirus made up
five minutes ago — hence the verification failure.

**Fix:** point Azure CLI's underlying `requests` library at the antivirus's
certificate file instead of disabling verification (never set
`ADAL_PYTHON_SSL_NO_VERIFY` — that turns off certificate checking entirely).

1. Find the antivirus's exported root certificate. For AVG/Avast it's
   typically:
   ```
   C:\ProgramData\AVG\Antivirus\wscert.pem
   ```
   (Confirm the antivirus is actually doing this by checking for a similar
   env var already set for other tools, e.g. `NODE_EXTRA_CA_CERTS` — if
   Node.js already needed this workaround, the path is right there.)

2. Set it as a **user** environment variable, permanently:
   ```powershell
   setx REQUESTS_CA_BUNDLE "C:\ProgramData\AVG\Antivirus\wscert.pem"
   ```
   This only affects *new* processes/terminals started after this point —
   close and reopen your terminal.

3. Verify:
   ```powershell
   az login
   ```

## Verify the toolchain offline

```powershell
./scripts/validate.ps1
```

Runs `terraform fmt -check` and `terraform validate` against every stage.
Touches no cloud resources and needs no Azure credentials.

## What you still can't do yet

`validate` proves a config is *well-formed* and internally consistent. It
does not prove Azure will *accept* it — quota, naming collisions, policy,
and RBAC only surface at `plan`/`apply` time, which needs a real,
authenticated subscription. See [01-cicd-setup.md](01-cicd-setup.md) for
how that authentication is wired up given this tenant's restrictions.
