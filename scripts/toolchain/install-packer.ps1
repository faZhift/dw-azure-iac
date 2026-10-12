#Requires -Version 7
<#
.SYNOPSIS
    Installs the pinned Packer and its Azure plugin on the owner's PC agent
    (Windows) for the tier-0 "Build agent image" stage (stage 08e).

.DESCRIPTION
    Same supply-chain rule as install-toolchain.sh: each download is the
    version in scripts/toolchain/versions.env and must match the SHA-256
    written there (taken from HashiCorp's published SHA256SUMS), or nothing
    is installed. The plugin is installed from that checked file with
    `packer plugins install --path`, so Packer never fetches anything
    itself. A version already installed is reused.

    Prints nothing secret. Sets the pipeline variables PACKER (the
    executable) and PACKER_PLUGIN_PATH for the job's later steps.
#>
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$pins = @{}
foreach ($line in Get-Content (Join-Path $PSScriptRoot 'versions.env')) {
    if ($line -match '^([A-Z0-9_]+)=(.*)$') { $pins[$Matches[1]] = $Matches[2] }
}
if (-not $IsWindows) { throw 'install-packer.ps1 is for the owner''s PC agent (Windows); the image is built only there (tier 0).' }

$root = Join-Path ($env:AGENT_TOOLSDIRECTORY ?? (Join-Path $env:LOCALAPPDATA 'iaclab-tools')) "iaclab-packer"
$packerDir = Join-Path $root "packer-$($pins.PACKER_VERSION)"
$pluginPath = Join-Path $root 'plugins'
$packer = Join-Path $packerDir 'packer.exe'
New-Item -ItemType Directory -Force $root, $pluginPath | Out-Null

function Get-Checked([string]$Url, [string]$Sha256, [string]$OutFile) {
    Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing
    $actual = (Get-FileHash -Algorithm SHA256 $OutFile).Hash.ToLowerInvariant()
    if ($actual -ne $Sha256.ToLowerInvariant()) {
        Remove-Item -Force $OutFile
        Write-Host "##vso[task.logissue type=error]SHA-256 mismatch for $Url - expected $Sha256, got $actual. Not installed."
        exit 1
    }
}

if (-not (Test-Path $packer)) {
    $zip = Join-Path $root 'packer.zip'
    Get-Checked "https://releases.hashicorp.com/packer/$($pins.PACKER_VERSION)/packer_$($pins.PACKER_VERSION)_windows_amd64.zip" $pins.PACKER_SHA256_WINDOWS_AMD64 $zip
    Expand-Archive -Path $zip -DestinationPath $packerDir -Force
    Remove-Item -Force $zip
}

$env:PACKER_PLUGIN_PATH = $pluginPath
$env:CHECKPOINT_DISABLE = '1'
$pv = $pins.PACKER_AZURE_PLUGIN_VERSION
$installed = & $packer plugins installed 2>$null | Where-Object { $_ -match "packer-plugin-azure_v$([regex]::Escape($pv))_" }
if (-not $installed) {
    $zip = Join-Path $root 'packer-plugin-azure.zip'
    Get-Checked "https://releases.hashicorp.com/packer-plugin-azure/$pv/packer-plugin-azure_${pv}_windows_amd64.zip" $pins.PACKER_AZURE_PLUGIN_SHA256_WINDOWS_AMD64 $zip
    $unzipped = Join-Path $root "plugin-$pv"
    Expand-Archive -Path $zip -DestinationPath $unzipped -Force
    Remove-Item -Force $zip
    $binary = Get-ChildItem $unzipped -Filter 'packer-plugin-azure*.exe' | Select-Object -First 1
    & $packer plugins install --path $binary.FullName github.com/hashicorp/azure
    Remove-Item -Recurse -Force $unzipped
}

Write-Host "##vso[task.setvariable variable=PACKER]$packer"
Write-Host "##vso[task.setvariable variable=PACKER_PLUGIN_PATH]$pluginPath"
Write-Host "##vso[task.setvariable variable=CHECKPOINT_DISABLE]1"
& $packer version
& $packer plugins installed
