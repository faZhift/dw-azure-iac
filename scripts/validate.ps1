#Requires -Version 7
<#
.SYNOPSIS
    Runs `terraform fmt -check` and `terraform validate` against every
    Terraform config in the repo. Fully offline apart from downloading
    provider schemas on first run.

.DESCRIPTION
    Mirrors exactly what the pipeline's Validate stage does (see
    azure-pipelines.yml), so a failure here is a failure there too, before
    you ever push.

.EXAMPLE
    ./scripts/validate.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
    Write-Error "terraform CLI not found on PATH. See docs/00-setup.md."
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$configDirs = Get-ChildItem -Path (Join-Path $repoRoot 'terraform') -Directory |
    Where-Object { Get-ChildItem -Path $_.FullName -Filter '*.tf' -File }

if ($configDirs.Count -eq 0) {
    Write-Host "No Terraform configs found under terraform/." -ForegroundColor Yellow
    return
}

Write-Host "Validating $($configDirs.Count) config(s)`n" -ForegroundColor Cyan

$failed = @()
foreach ($dir in $configDirs) {
    $relative = [IO.Path]::GetRelativePath($repoRoot, $dir.FullName)
    Write-Host "== $relative ==" -ForegroundColor Cyan

    Write-Host "  fmt -check " -NoNewline
    & terraform "-chdir=$($dir.FullName)" fmt -check -diff | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL (run 'terraform fmt' to fix)" -ForegroundColor Red
        $failed += "$relative (fmt)"
        continue
    }
    Write-Host "OK" -ForegroundColor Green

    Write-Host "  init -backend=false " -NoNewline
    $initOutput = & terraform "-chdir=$($dir.FullName)" init -backend=false -input=false 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL" -ForegroundColor Red
        $initOutput | ForEach-Object { Write-Host "      $_" -ForegroundColor Red }
        $failed += "$relative (init)"
        continue
    }
    Write-Host "OK" -ForegroundColor Green

    Write-Host "  validate " -NoNewline
    $validateOutput = & terraform "-chdir=$($dir.FullName)" validate 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL" -ForegroundColor Red
        $validateOutput | ForEach-Object { Write-Host "      $_" -ForegroundColor Red }
        $failed += "$relative (validate)"
        continue
    }
    Write-Host "OK" -ForegroundColor Green
}

Write-Host ''
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) check(s) failed:" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "All configs validated." -ForegroundColor Green
