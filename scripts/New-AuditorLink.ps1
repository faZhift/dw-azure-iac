# Prints a time-limited, read-only link to one compliance evidence snapshot
# for an auditor (roadmap C3). Run by the owner; creates nothing in Azure.
#
# The link is a user-delegation SAS (shared access signature): signed with
# the owner's Microsoft Entra ID identity, not an account key (the evidence
# accounts have none), valid at most 7 days (Azure's limit), read-only. It
# opens index.html, and every page passes it on to every document link, so
# one link opens the whole site. Every page the auditor opens is logged
# (StorageRead, in log-iaclab-platform-wus).
#
#   pwsh -NoProfile -File scripts/New-AuditorLink.ps1                       # newest snapshot, West US, 7 days
#   pwsh -NoProfile -File scripts/New-AuditorLink.ps1 -Region cnc -Days 3
#   pwsh -NoProfile -File scripts/New-AuditorLink.ps1 -Snapshot 2026-10-06-build140-1a2b3c4
#
# The link reads the whole compliance-evidence container (every snapshot),
# not just the one it opens. To revoke EVERY outstanding link for an
# account at once (a break-glass, owner's decision):
#   az storage account revoke-delegation-keys -n stiaclabevidence<region> -g rg-iaclab-evidence-<region>

[CmdletBinding()]
param(
    [ValidateSet('wus', 'cnc')] [string] $Region = 'wus',
    [ValidateRange(1, 7)] [int] $Days = 7,
    [string] $Snapshot
)

$ErrorActionPreference = 'Stop'
$account = "stiaclabevidence$Region"
$container = 'compliance-evidence'

if (-not $Snapshot) {
    # Snapshot folders start with their date, so the last name is the newest.
    $Snapshot = @(az storage blob list --auth-mode login --account-name $account --container-name $container `
        --delimiter '/' --query "[].name" -o tsv) | Where-Object { $_ -match '/$' } | Sort-Object | Select-Object -Last 1
    if ($LASTEXITCODE -ne 0 -or -not $Snapshot) { throw "No snapshots found in $account/$container." }
    $Snapshot = $Snapshot.TrimEnd('/')
}
$null = az storage blob show --auth-mode login --account-name $account --container-name $container --name "$Snapshot/index.html" -o none 2>$null
if ($LASTEXITCODE -ne 0) { throw "Snapshot '$Snapshot' has no index.html in $account/$container." }

# Start a few minutes back (clock skew); end just inside the 7-day limit.
$now = (Get-Date).ToUniversalTime()
$start = $now.AddMinutes(-5).ToString('yyyy-MM-ddTHH:mmZ')
$expiryTime = $now.AddDays($Days).AddMinutes(-5)
$sas = az storage container generate-sas --auth-mode login --as-user --account-name $account --name $container `
    --permissions r --https-only --start $start --expiry $expiryTime.ToString('yyyy-MM-ddTHH:mmZ') -o tsv
if ($LASTEXITCODE -ne 0 -or -not $sas) { throw 'Could not create the link (you need Storage Blob Data Contributor or Reader on the container).' }

Write-Host "Snapshot: $Snapshot ($account)"
Write-Host "Valid until: $($expiryTime.ToString('yyyy-MM-dd HH:mm')) UTC (read-only; anyone holding it can read every snapshot until then)"
Write-Output "https://$account.blob.core.windows.net/$container/$Snapshot/index.html?$sas"
