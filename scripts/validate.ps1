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

    Root configs (terraform/shared/*, terraform/environments/*) get the
    full treatment: fmt -check, init -backend=false, validate. Modules
    (terraform/modules/*) only get fmt -check - a bare module has no
    provider block of its own (it inherits one from whichever environment
    calls it), so `terraform validate` run directly inside a module
    directory fails for reasons that have nothing to do with whether the
    module is actually correct. Modules are exercised for real when their
    calling environment is validated.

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
$terraformRoot = Join-Path $repoRoot 'terraform'

$rootDirs = @()
if (Test-Path (Join-Path $terraformRoot 'shared')) {
    $rootDirs += Get-ChildItem -Directory (Join-Path $terraformRoot 'shared')
}
if (Test-Path (Join-Path $terraformRoot 'environments')) {
    $rootDirs += Get-ChildItem -Path (Join-Path $terraformRoot 'environments') -Directory
}

$moduleDirs = @()
if (Test-Path (Join-Path $terraformRoot 'modules')) {
    $moduleDirs += Get-ChildItem -Path (Join-Path $terraformRoot 'modules') -Directory
}

if ($rootDirs.Count -eq 0 -and $moduleDirs.Count -eq 0) {
    Write-Host "No Terraform configs found under terraform/." -ForegroundColor Yellow
    return
}

Write-Host "Validating $($rootDirs.Count) root config(s), fmt-checking $($moduleDirs.Count) module(s)`n" -ForegroundColor Cyan

$failed = @()

foreach ($dir in $rootDirs) {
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

foreach ($dir in $moduleDirs) {
    $relative = [IO.Path]::GetRelativePath($repoRoot, $dir.FullName)
    Write-Host "== $relative (module) ==" -ForegroundColor Cyan

    Write-Host "  fmt -check " -NoNewline
    & terraform "-chdir=$($dir.FullName)" fmt -check -diff | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL (run 'terraform fmt' to fix)" -ForegroundColor Red
        $failed += "$relative (fmt)"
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
