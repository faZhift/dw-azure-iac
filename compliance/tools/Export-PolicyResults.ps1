# Exports the subscription's Azure Policy compliance results for the
# report-only assignments (pa-iaclab-audit-*, compliance phase C2) to one
# JSON file, which Build-ComplianceSite.ps1 renders as GEN-POLICY. Run by
# the pipeline's Publish Evidence stage after every deploy, so each
# evidence snapshot carries the policy results of that moment. Read-only:
# it only queries Azure Policy.
#
#   pwsh -NoProfile -File compliance/tools/Export-PolicyResults.ps1 -OutPath policy-results.json

[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $OutPath,
    [string] $Prefix = 'pa-iaclab-audit-'
)

$ErrorActionPreference = 'Stop'
function Invoke-AzJson([string[]] $AzArgs) {
    $out = & az @AzArgs -o json
    if ($LASTEXITCODE -ne 0) { throw "az $($AzArgs -join ' ') failed (exit $LASTEXITCODE)" }
    $out | ConvertFrom-Json -Depth 50
}

$sub = Invoke-AzJson @('account', 'show', '--query', '{id:id, name:name}')
$assignments = @(Invoke-AzJson @('policy', 'assignment', 'list', '--query', "[?starts_with(name, '$Prefix')].{name:name, displayName:displayName, id:id}"))
if (-not $assignments) { throw "No policy assignments named $Prefix* in subscription $($sub.name)." }

# Policy results name definitions by ID only; one lookup gives readable names.
$names = @{}
foreach ($d in Invoke-AzJson @('policy', 'definition', 'list', '--query', '[].{id:id, name:displayName}')) { $names[$d.id.ToLower()] = $d.name }

$rows = foreach ($a in $assignments | Sort-Object name) {
    $s = (Invoke-AzJson @('policy', 'state', 'summarize', '--policy-assignment', $a.name)).policyAssignments | Select-Object -First 1
    $count = { param($details, $state) [int](@($details | Where-Object complianceState -eq $state).count | Measure-Object -Sum).Sum }
    [ordered]@{
        name                  = $a.name
        displayName           = $a.displayName
        nonCompliantResources = [int]$s.results.nonCompliantResources
        compliantResources    = & $count $s.results.resourceDetails 'compliant'
        nonCompliantPolicies  = [int]$s.results.nonCompliantPolicies
        nonCompliant          = @($s.policyDefinitions | Where-Object { $_.results.nonCompliantResources -gt 0 } |
            Sort-Object { $_.results.nonCompliantResources } -Descending | ForEach-Object {
                [ordered]@{
                    policy    = $names[$_.policyDefinitionId.ToLower()] ?? $_.policyDefinitionId
                    sections  = @($_.policyDefinitionGroupNames)
                    resources = [int]$_.results.nonCompliantResources
                }
            })
    }
}

[ordered]@{
    exportedAt   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
    subscription = $sub.name
    assignments  = @($rows)
} | ConvertTo-Json -Depth 10 | Set-Content -Path $OutPath -Encoding utf8
Write-Host "Exported $(@($rows).Count) policy assignments to $OutPath."
