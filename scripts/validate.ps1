#Requires -Version 7
<#
.SYNOPSIS
    Compiles and lints every Bicep file in the repo. Fully offline.

.DESCRIPTION
    Proves templates are well-formed and their resource schemas are valid.
    Touches no Azure resources and needs no credentials.

.EXAMPLE
    ./scripts/validate.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    Write-Error "bicep CLI not found on PATH. See docs/00-setup.md."
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$templates = Get-ChildItem -Path $repoRoot -Filter '*.bicep' -Recurse -File

if ($templates.Count -eq 0) {
    Write-Host "No .bicep files found." -ForegroundColor Yellow
    return
}

Write-Host "Validating $($templates.Count) template(s)`n" -ForegroundColor Cyan

$failed = @()
foreach ($t in $templates) {
    $relative = [IO.Path]::GetRelativePath($repoRoot, $t.FullName)
    Write-Host "  $relative " -NoNewline

    # --stdout compiles without leaving main.json files behind.
    $output = & bicep build $t.FullName --stdout 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL" -ForegroundColor Red
        $output | Where-Object { $_ -match 'Error|Warning' } | ForEach-Object {
            Write-Host "      $_" -ForegroundColor Red
        }
        $failed += $relative
        continue
    }

    # Warnings surface here even when the build succeeds.
    $lint = & bicep lint $t.FullName 2>&1
    if ($lint) {
        Write-Host "WARN" -ForegroundColor Yellow
        $lint | ForEach-Object { Write-Host "      $_" -ForegroundColor Yellow }
    }
    else {
        Write-Host "OK" -ForegroundColor Green
    }
}

Write-Host ''
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) template(s) failed:" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "All templates compiled." -ForegroundColor Green
