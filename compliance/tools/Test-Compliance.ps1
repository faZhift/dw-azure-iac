# Completeness check for the compliance registries. Runs in the pipeline's
# Validate stage on every pull request and merge; exit code 1 fails the
# run. Errors = the catalog is inconsistent (must fix). Warnings = known,
# tracked incompleteness (e.g. a framework whose crosswalk is pending).
#
#   pwsh -NoProfile -File compliance/tools/Test-Compliance.ps1

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Compliance.psm1') -Force
$data = Import-ComplianceData
$root = $data.RepoRoot
$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

function Test-Required($obj, [string[]] $keys, [string] $what) {
    foreach ($k in $keys) { if (-not $obj.ContainsKey($k) -or $null -eq $obj[$k] -or "$($obj[$k])" -eq '') { $errors.Add("$what is missing '$k'") } }
}

# ---- Frameworks ------------------------------------------------------------
$fwIds = @($data.Frameworks.Id)
$docIds = @($data.Documents.Id)
$fwIds | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $errors.Add("Duplicate framework Id '$($_.Name)'") }
foreach ($fw in $data.Frameworks) {
    Test-Required $fw @('Id', 'Name', 'Kind', 'Publisher', 'Source', 'License', 'Documents') "Framework '$($fw.Id)'"
    foreach ($d in $fw.Documents) { if ($d -notin $docIds) { $errors.Add("Framework '$($fw.Id)' lists unknown document '$d'") } }
}

# ---- Documents -------------------------------------------------------------
$docIds | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $errors.Add("Duplicate document Id '$($_.Name)'") }
foreach ($doc in $data.Documents) {
    Test-Required $doc @('Id', 'Type', 'Title', 'Source', 'Owner', 'Review') "Document '$($doc.Id)'"
    if ($doc.Type -notin $ValidDocType) { $errors.Add("Document '$($doc.Id)' has invalid Type '$($doc.Type)'") }
    switch ($doc.Type) {
        'Generated' {
            $gen = ($doc.Source -split ':')[0]
            if ($gen -notin ($Generators + 'FrameworkMatrix')) { $errors.Add("Document '$($doc.Id)' uses unknown generator '$($doc.Source)'") }
            if ($gen -eq 'FrameworkMatrix' -and ($doc.Source -split ':')[1] -notin $fwIds) { $errors.Add("Document '$($doc.Id)' targets unknown framework '$($doc.Source)'") }
        }
        'Reference' { if (-not (Test-Path (Join-Path $root $doc.Source))) { $errors.Add("Document '$($doc.Id)' references missing file '$($doc.Source)'") } }
        default {
            $path = Join-Path $root 'compliance' 'documents' $doc.Source
            if (-not (Test-Path $path)) { $errors.Add("Document '$($doc.Id)' file missing: compliance/documents/$($doc.Source)") }
            else {
                foreach ($m in [regex]::Matches((Get-Content $path -Raw), '\{\{([a-z-]+)(?::([A-Za-z0-9.\-]+))?\}\}')) {
                    $tok = $m.Groups[1].Value; $arg = $m.Groups[2].Value
                    switch ($tok) {
                        'link'           { if ($arg -notin $docIds) { $errors.Add("compliance/documents/$($doc.Source): {{link:$arg}} - unknown document") } }
                        'control'        { if ($arg -notin $data.Controls.Id) { $errors.Add("compliance/documents/$($doc.Source): {{control:$arg}} - unknown control") } }
                        'gaps-table'     { }
                        'accepted-risks' { }
                        default          { $errors.Add("compliance/documents/$($doc.Source): unknown token {{$tok}}") }
                    }
                }
            }
        }
    }
}
$unused = $docIds | Where-Object { $_ -notin ($data.Frameworks.Documents) -and $_ -notlike 'REF-*' }
foreach ($u in $unused) { $warnings.Add("Document '$u' is not listed by any framework") }

# ---- Controls --------------------------------------------------------------
$ctlIds = @($data.Controls.Id)
$ctlIds | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $errors.Add("Duplicate control Id '$($_.Name)'") }
$gapIds = [System.Collections.Generic.List[string]]::new()
foreach ($ctl in $data.Controls) {
    $w = "Control '$($ctl.Id)' ($($ctl.File))"
    Test-Required $ctl @('Id', 'Title', 'Status', 'Responsibility', 'Implementation', 'Evidence', 'Mappings', 'MappingSource') $w
    if ($ctl.Status -notin $ValidStatus) { $errors.Add("$w has invalid Status '$($ctl.Status)'") }
    if ($ctl.Responsibility -notin $ValidResponsibility) { $errors.Add("$w has invalid Responsibility '$($ctl.Responsibility)'") }
    $gaps = if ($ctl.ContainsKey('Gaps')) { @($ctl.Gaps) } else { @() }
    if ($ctl.Status -in @('Partially implemented', 'Planned', 'Risk accepted') -and $gaps.Count -eq 0) { $errors.Add("$w is '$($ctl.Status)' but lists no gap") }
    if ($ctl.Status -eq 'Not applicable' -and -not $ctl.ContainsKey('Rationale')) { $errors.Add("$w is 'Not applicable' without a Rationale") }
    foreach ($ev in @($ctl.Evidence)) {
        $kind, $ref = $ev -split ':', 2
        switch ($kind) {
            'repo'     { if (-not (Test-Path (Join-Path $root $ref))) { $errors.Add("$w evidence '$ev' - path not found") } }
            'doc'      { if ($ref -notin $docIds) { $errors.Add("$w evidence '$ev' - unknown document") } }
            'pr'       { if ($ref -notmatch '^\d+$') { $errors.Add("$w evidence '$ev' - PR must be a number") } }
            'build'    { if ($ref -notmatch '^\d+$') { $errors.Add("$w evidence '$ev' - build must be a number") } }
            'pipeline' { }
            'policy'   { }
            default    { $errors.Add("$w evidence '$ev' - unknown kind '$kind'") }
        }
    }
    foreach ($fw in $ctl.Mappings.Keys) { if ($fw -notin $fwIds) { $errors.Add("$w maps to unknown framework '$fw'") } }
    foreach ($g in $gaps) {
        Test-Required $g @('Id', 'Description', 'Blocker', 'Cost', 'RequiredBy', 'Remediation') "$w gap '$($g.Id)'"
        if ($g.Blocker -notin $ValidBlocker) { $errors.Add("$w gap '$($g.Id)' has invalid Blocker '$($g.Blocker)'") }
        foreach ($fw in @($g.RequiredBy)) { if ($fw -notin $fwIds) { $errors.Add("$w gap '$($g.Id)' requires unknown framework '$fw'") } }
        if ($gapIds.Contains($g.Id)) { $errors.Add("Duplicate gap Id '$($g.Id)'") } else { $gapIds.Add($g.Id) }
    }
}

# ---- Resource map vs Terraform code -----------------------------------------
$mapped = @($data.ResourceTypes.Type)
foreach ($t in Get-TerraformResourceTypes -RepoRoot $root) {
    if ($t -notin $mapped) { $errors.Add("Terraform resource type '$t' is not in compliance/resource-map.psd1 - map it to its controls (and give it a diagnostic setting if it has log categories)") }
}
foreach ($rt in $data.ResourceTypes) {
    foreach ($c in $rt.Controls) { if ($c -notin $ctlIds) { $errors.Add("resource-map: '$($rt.Type)' maps to unknown control '$c'") } }
}

# ---- Coverage (warnings: tracked, not failures) ----------------------------
foreach ($fw in $data.Frameworks | Where-Object Id -ne 'NIST-800-53') {
    $n = @($data.Controls | Where-Object { $_.Mappings.ContainsKey($fw.Id) }).Count
    if ($n -eq 0) { $warnings.Add("Framework '$($fw.Id)': no control mappings yet (crosswalk pending, phase C1c)") }
}

# ---- Report ------------------------------------------------------------------
$gapsAll = @(Get-ComplianceGaps $data)
Write-Host ("Catalog: {0} frameworks, {1} documents, {2} controls, {3} open gaps, {4} resource types mapped." -f $fwIds.Count, $docIds.Count, $ctlIds.Count, $gapsAll.Count, $mapped.Count)
foreach ($w in $warnings) { Write-Host "WARNING: $w" }
if ($errors.Count) {
    foreach ($e in $errors) { Write-Host "##vso[task.logissue type=error]$e"; Write-Host "ERROR: $e" }
    Write-Host "$($errors.Count) error(s)."
    exit 1
}
Write-Host 'Compliance catalog is complete and consistent.'
