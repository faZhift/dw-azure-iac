# Writes the showcase's nightly posture file (S-4c; design
# docs/design-showcase.md section 8): Azure Policy for EVERY assignment
# that applies to the subscription - ours by name, the rest (assigned
# above it by the hosting tenant, or by the Azure platform) counted, with
# their findings by policy only - and the nightly checks' results. The
# pipeline's PublicPosture job runs it, leak-checks the file
# (Test-PublicEdition.ps1) and uploads it, write-once, to public-showcase
# in both evidence accounts; the review app shows it (src/showcase.ts).
# Read-only: it only queries Azure Policy. No IDs: assignment and
# definition IDs never leave this script.
#
#   pwsh -NoProfile -File compliance/tools/Export-PublicPosture.ps1 -OutPath posture.json -Run 20261027.11 -Commit <sha> -Checks 'Drift Report=Succeeded;Legal holds match the register=Succeeded'

[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $OutPath,
    [Parameter(Mandatory)] [string] $Run,
    [Parameter(Mandatory)] [string] $Commit,
    # The nightly jobs' results, as 'Name=Result;Name=Result' (a plain
    # string, so -File can pass it).
    [string] $Checks = ''
)

$ErrorActionPreference = 'Stop'
$checkList = @($Checks -split ';' | Where-Object { $_.Trim() } | ForEach-Object {
    $name, $result = $_ -split '=', 2
    [ordered]@{ name = $name.Trim(); result = "$result".Trim() }
})
function Invoke-AzJson([string[]] $AzArgs) {
    $out = & az @AzArgs -o json
    if ($LASTEXITCODE -ne 0) { throw "az $($AzArgs[0..2] -join ' ') failed (exit $LASTEXITCODE)" }
    $out | ConvertFrom-Json -Depth 50
}

# Ours: the pa-iaclab-* assignments (shared/subscription) and Defender for
# Cloud's default, which exemptions.tf governs. The default's display name
# carries the subscription ID, so it gets a fixed label.
$ourLabel = @{ 'securitycenterbuiltin' = 'Microsoft cloud security benchmark (Defender for Cloud default)' }
$displayNames = @{}
foreach ($a in Invoke-AzJson @('policy', 'assignment', 'list', '--query', '[].{name:name, displayName:displayName}')) { $displayNames[$a.name.ToLower()] = $a.displayName }

# Each state's "count" field, summed - not @(...).count, the array's own
# length (the bug Export-PolicyResults.ps1 had until 2026-10-27).
$count = { param($details, $state) [int](@($details | Where-Object complianceState -eq $state | ForEach-Object { $_.count }) | Measure-Object -Sum).Sum }
$definitionNames = @{}
$ours = @(); $notOurs = @(); $notOursAssignments = 0
foreach ($s in (Invoke-AzJson @('policy', 'state', 'summarize')).policyAssignments) {
    $name = ($s.policyAssignmentId -split '/')[-1].ToLower()
    if ($name -like 'pa-iaclab-*' -or $ourLabel.ContainsKey($name)) {
        $ours += [ordered]@{
            name         = $ourLabel[$name] ?? $displayNames[$name] ?? $name
            compliant    = & $count $s.results.resourceDetails 'compliant'
            nonCompliant = & $count $s.results.resourceDetails 'noncompliant'
            exempt       = & $count $s.results.resourceDetails 'exempt'
        }
        continue
    }
    $notOursAssignments++
    foreach ($d in @($s.policyDefinitions | Where-Object { $_.results.nonCompliantResources -gt 0 })) {
        $id = $d.policyDefinitionId
        if (-not $definitionNames.ContainsKey($id)) {
            # A built-in definition is readable by anyone; one defined above
            # the subscription may not be - then it's named generically.
            $definitionNames[$id] = 'A policy assigned above this subscription'
            if ($id -match '^/providers/Microsoft\.Authorization/policyDefinitions/([0-9a-f-]{36})$') {
                $shown = & az policy definition show --name $Matches[1] --query displayName -o tsv 2>$null
                if ($LASTEXITCODE -eq 0 -and $shown) { $definitionNames[$id] = $shown.Trim() }
            }
        }
        $notOurs += [ordered]@{ policy = $definitionNames[$id]; nonCompliant = [int]$d.results.nonCompliantResources }
    }
}
if (-not $ours) { throw 'No pa-iaclab-* policy results: Azure Policy could not be read, so no posture is written.' }

$posture = [ordered]@{
    schema      = 1
    run         = $Run
    commit      = $Commit.Substring(0, [Math]::Min(7, $Commit.Length))
    generatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    policy      = [ordered]@{
        ours               = @($ours | Sort-Object { $_.name })
        notOursAssignments = $notOursAssignments
        notOurs            = @($notOurs)
    }
    checks      = $checkList
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent ([IO.Path]::GetFullPath($OutPath))) | Out-Null
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutPath), ($posture | ConvertTo-Json -Depth 6) + "`n", [Text.UTF8Encoding]::new($false))
$sum = 0; foreach ($o in $ours) { $sum += $o.nonCompliant }
Write-Host "Posture written: $($ours.Count) of our assignments ($sum non-compliant resources), $notOursAssignments not ours ($($notOurs.Count) finding(s)), $($checkList.Count) check(s)."
