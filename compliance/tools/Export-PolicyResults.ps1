# Exports the subscription's Azure Policy compliance results for the
# project's policy assignments (pa-iaclab-*: the report-only compliance
# initiatives of phase C2, the data_classification audit and the deny
# guardrails) to one JSON file, which Build-ComplianceSite.ps1 renders as GEN-POLICY. Run by
# the pipeline's Publish Evidence stage after every deploy, so each
# evidence snapshot carries the policy results of that moment. Read-only:
# it only queries Azure Policy.
#
#   pwsh -NoProfile -File compliance/tools/Export-PolicyResults.ps1 -OutPath policy-results.json

[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $OutPath,
    [string] $Prefix = 'pa-iaclab-'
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
    # Each state's "count" field, summed. Not @(...).count: that is the
    # array's own length (1), which GEN-POLICY showed as every assignment's
    # compliant resources from 2026-10-05 until S-4c (2026-10-27).
    $count = { param($details, $state) [int](@($details | Where-Object complianceState -eq $state | ForEach-Object { $_.count }) | Measure-Object -Sum).Sum }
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

# Accepted findings (terraform/shared/subscription/exemptions.tf): their
# resources show as Exempt, not non-compliant, so GEN-POLICY lists the
# exemptions with their reasons. One row per group ("Waiver: <group>"),
# across initiatives and scopes (subscription and resource groups).
$exemptions = @(Invoke-AzJson @('policy', 'exemption', 'list', '--disable-scope-strict-match', '--query', "[?starts_with(name, 'ex-iaclab-')].{group:displayName, category:exemptionCategory, reason:description, expiresOn:expiresOn, assignment:policyAssignmentId, checks:length(policyDefinitionReferenceIds)}") |
    Group-Object group | Sort-Object Name | ForEach-Object {
        [ordered]@{
            group       = $_.Name
            category    = $_.Group[0].category
            reason      = $_.Group[0].reason
            expiresOn   = ([datetime]$_.Group[0].expiresOn).ToUniversalTime().ToString('yyyy-MM-dd')
            initiatives = @($_.Group | ForEach-Object { ($_.assignment -split '/')[-1] -replace '^pa-iaclab-(audit-)?' } | Sort-Object -Unique)
            checks      = [int]($_.Group | Measure-Object checks -Sum).Sum
        }
    })

[ordered]@{
    exportedAt   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
    subscription = $sub.name
    assignments  = @($rows)
    exemptions   = $exemptions
} | ConvertTo-Json -Depth 10 | Set-Content -Path $OutPath -Encoding utf8
Write-Host "Exported $(@($rows).Count) policy assignments and $($exemptions.Count) exemption groups to $OutPath."
