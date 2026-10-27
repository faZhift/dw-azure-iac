# Builds the audit site from the compliance registries: one self-contained
# index.html (pick a framework -> glossary of its documents -> links) and
# one self-contained page per document under docs/. Nothing here is edited
# by hand: authored documents come from compliance/documents (changed by
# PR), everything else is generated from the catalog, the Terraform code,
# git history and (in the pipeline) Terraform state.
#
# Every page appends its own query string to every relative link, so an
# auditor given ONE time-limited link to index.html (a SAS - shared access
# signature - for the container) can open every document from it.
#
# Two editions (showcase design section 5, ADR-0015):
#   Private  the audit record, stored in the write-once evidence snapshots:
#            everything, with links into the private repository and runs.
#   Public   what visitors to the showcase may read: built from the same
#            commit through the publication filter (compliance/
#            publication.psd1) - people and organizations as roles, IDs
#            withheld, licensed titles dropped, private links as plain
#            text. compliance/tools/Test-PublicEdition.ps1 then checks the
#            output and fails the build on anything that must not appear.
#
#   pwsh -NoProfile -File compliance/tools/Build-ComplianceSite.ps1 [-OutDir out/compliance-site] [-Edition Public]

[CmdletBinding()]
param(
    [string] $OutDir,
    [string] $InventoryPath,  # optional JSON from the pipeline: [{ root, address, type, name, location }]
    [string] $PolicyResultsPath,  # optional JSON from Export-PolicyResults.ps1 (Publish Evidence stage)
    [string] $RepoUrl = 'https://dev.azure.com/ETSU-WATSOND4/dw-azure-iac/_git/dw-azure-iac',
    [string] $BuildUrl = 'https://dev.azure.com/ETSU-WATSOND4/dw-azure-iac/_build/results?buildId=',
    [ValidateSet('Private', 'Public')] [string] $Edition = 'Private'
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Compliance.psm1') -Force
$data = Import-ComplianceData
$root = $data.RepoRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'out' 'compliance-site' }
$commit = (git -C $root rev-parse HEAD 2>$null) ?? 'unknown'
$stamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
$docById = @{}; foreach ($d in $data.Documents) { $docById[$d.Id] = $d }
$ctlById = @{}; foreach ($c in $data.Controls) { $ctlById[$c.Id] = $c }
$gaps = @(Get-ComplianceGaps $data)
$public = $Edition -eq 'Public'
$pub = if ($public) { Import-PowerShellDataFile (Join-Path $root 'compliance' 'publication.psd1') }
$omit = @(if ($public) { $pub.Omit })

# ---- Helpers ----------------------------------------------------------------
function Cell([string] $s) { ($s -replace '\|', '\|' -replace "`r?`n", ' ').Trim() }
function DocLink([string] $id) { if ($id -in $omit) { Cell $docById[$id].Title } else { "[$(Cell $docById[$id].Title)]($id.html)" } }
function CtlLink([string] $id) { "[$id](GEN-SSP.html#$($id.ToLower()))" }
function EvidenceLink([string] $ev) {
    $kind, $ref = $ev -split ':', 2
    # The public edition can't link into the private repository or runs:
    # the reference stays, as plain text a reader can ask about.
    if ($public -and $kind -in 'repo', 'pr', 'build') {
        return $(switch ($kind) { 'repo' { "``$ref``" } 'pr' { "PR $ref" } 'build' { "build $ref" } })
    }
    switch ($kind) {
        'repo'  { "[$ref]($RepoUrl`?path=/$ref&version=GC$commit)" }
        'doc'   { DocLink $ref }
        'pr'    { "[PR #$ref]($RepoUrl/pullrequest/$ref)" }
        'build' { "[build $ref]($BuildUrl$ref)" }
        'url'   { "[$(([uri]$ref).Host + ([uri]$ref).AbsolutePath.TrimEnd('/'))]($ref)" }
        default { "$kind`: $ref" }
    }
}
function ControlBlock($c) {
    "**$($c.Id) - $($c.Title)** ($(CtlLink $c.Id)) - *Status:* $($c.Status) - *Responsibility:* $($c.Responsibility)`n`n$($c.Implementation)"
}
function GapsTable($list) {
    if (-not @($list).Count) { return '_No open gaps._' }
    $t = "| Gap | Control | Weakness | Blocker | Cost | Required by | Planned action / what would be done |`n|---|---|---|---|---|---|---|`n"
    foreach ($g in $list) { $t += "| $($g.Id) | $(CtlLink $g.Control) | $(Cell $g.Description) | $($g.Blocker) | $(Cell $g.Cost) | $($g.RequiredBy -join ', ') | $(Cell $g.Remediation) |`n" }
    $t
}
# The risk register (compliance/risks.psd1), highest residual score first.
function RiskRegister {
    $rr = $data.RiskRegister
    $list = @($rr.Risks | Sort-Object @{ Expression = { $_.ResidualLikelihood * $_.ResidualImpact }; Descending = $true }, Id)
    if (-not $list.Count) { return '_No risks recorded._' }
    $bands = $list | Group-Object { Get-RiskBand ($_.ResidualLikelihood * $_.ResidualImpact) } -AsHashTable
    $n = { param($b) if ($bands -and $bands.ContainsKey($b)) { @($bands[$b]).Count } else { 0 } }
    $src = ($list | Group-Object Source | Sort-Object Count -Descending | ForEach-Object { "$($_.Count) $($_.Name.ToLower())" }) -join ', '
    $t = "Assessed **$($rr.Assessed)**: $($list.Count) risks ($src). Residual: **$(& $n 'Treat')** outside the appetite, **$(& $n 'Exception')** recorded exceptions (7-14), **$(& $n 'Accept')** accepted (1-6).`n`n" +
        "| Risk | Source | Asset | Threat | Inherent | Treatment | Measures today | Residual | Appetite | Controls | Gaps |`n|---|---|---|---|---|---|---|---|---|---|---|`n"
    foreach ($r in $list) {
        $res = $r.ResidualLikelihood * $r.ResidualImpact
        $g = if ($r.ContainsKey('Gaps')) { @($r.Gaps) -join ', ' } else { '' }
        $t += "| **$($r.Id)** $(Cell $r.Title) | $($r.Source) | $(Cell $r.Asset) | $(Cell $r.Threat) | $($r.Likelihood) x $($r.Impact) = $($r.Likelihood * $r.Impact) | $($r.Treatment) | $(Cell $r.Measures) | $($r.ResidualLikelihood) x $($r.ResidualImpact) = **$res** | $(Get-RiskBand $res) | $((@($r.Controls) | ForEach-Object { CtlLink $_ }) -join ', ') | $g |`n"
    }
    $t
}
function FrameworkRows([string] $fw) { Get-FrameworkRows $data $fw }
function MetBy($r) {
    $a = @($r.Controls | ForEach-Object {
        $line = "$(CtlLink $_.Id) $($_.Status)"
        if ($_.Status -eq 'Inherited') {
            $ms = @(@($_.Evidence) | Where-Object { $_ -like 'url:*' } | ForEach-Object { EvidenceLink $_ })
            if ($ms.Count) { $line += " <small>(Microsoft: $($ms -join ', '))</small>" }
        }
        $line
    })
    if (@($r.Unassessed).Count) { $a += "<small>not yet assessed: $($r.Unassessed -join ', ')</small>" }
    if (-not $a.Count) { $a = @('_no 800-53 control in the crosswalk; needs a direct assessment_') }
    if ($r.Via) { $a += "<small>mapped via: $(Cell $r.Via)</small>" }
    $a -join '<br>'
}
function SourceNote([string] $fw) {
    $cat = $data.Catalogs[$fw]
    if (-not $cat) { return '' }
    $src = ($cat.sources | ForEach-Object {
        $label = if (@($cat.sources).Count -gt 3) { ($_.title -split ' - ')[-1] } else { $_.title }   # many pages: name each by its part
        $proof = if ($_.PSObject.Properties['authored'] -and $_.authored) { 'summarised by the author' } else { "SHA-256 ``$($_.sha256.Substring(0,16))...``" }
        "[$label]($($_.url)) (retrieved $($_.retrieved), $proof)"
    }) -join '; '
    if (@($cat.sources).Count -gt 3) { $src = "$(@($cat.sources)[0].publisher), $(@($cat.sources).Count) pages: $src" }
    $e = $cat.edition
    $ed = "**Edition:** $($e.catalogued). Newest: $($e.latest) ([publisher]($($e.evidence)), checked $($e.checked)). " +
          $(if ($e.current) { 'Current.' } else { "**Superseded** - the upgrade is tracked as gap ``$($e.gap)``." }) +
          $(if ($e.PSObject.Properties['measured']) { " $($e.measured)." } else { '' })
    "`n`n> **Control list and crosswalk:** $src. $($cat.notes)`n>`n> $ed`n"
}
function StatusSummary($rows) {
    (@($rows) | Group-Object Status -NoElement | Sort-Object Name | ForEach-Object { "**$($_.Count)** $($_.Name.ToLower())" }) -join ' - '
}

# ---- Generated documents (return Markdown) -----------------------------------
function Gen-FrameworkMatrix([string] $fw) {
    $f = $data.Frameworks | Where-Object Id -eq $fw
    $rows = @(FrameworkRows $fw)
    $dropTitles = $public -and $fw -in $pub.DropTitles
    $md = "Framework: **$($f.Name)**. Each $($f.Publisher) control is met by one or more controls in this environment's catalog (keyed by NIST SP 800-53 Rev. 5; details in $(DocLink 'GEN-SSP')). $($f.License).$(SourceNote $fw)`n"
    if ($rows.Count) {
        $md += "$($rows.Count) controls: $(StatusSummary $rows).`n`n| $($f.Id) control | Status | Met by |`n|---|---|---|`n"
        if ($dropTitles) { $md = $md.Replace("`n$($rows.Count) controls:", "`n> **Public edition:** this framework's control titles are the publisher's licensed text, so only their IDs are shown here.`n`n$($rows.Count) controls:") }
        foreach ($r in $rows) { $md += "| **$($r.Id)**$(if (-not $dropTitles) { ' ' + (Cell $r.Title) }) | $($r.Status) | $(MetBy $r) |`n" }
    } else {
        $md += "> **Mapping pending.** This framework's controls are mapped to the catalog from an official crosswalk in phase C1c. Until then, the gaps below are already tracked against it.`n"
    }
    $md += "`n## Open gaps that this framework requires`n`n" + (GapsTable ($gaps | Where-Object { $_.RequiredBy -contains $fw }))
    $md
}
function Gen-SoA {
    $rows = @(FrameworkRows 'ISO27001')
    $annex = @($rows | Where-Object Id -like 'A.*'); $clauses = @($rows | Where-Object Id -notlike 'A.*')
    $md = "Statement of Applicability for the system in $(DocLink 'ISMS-SCOPE'). All **$($annex.Count) Annex A controls** are listed and none is excluded: the system is held to the standard of a certified one and handles student, health and payment data (see the scope). Physical controls are applicable but **inherited** from Microsoft Azure (see $(DocLink 'STMT-PHYSICAL')). " +
        "Control names are this project's own short names; ISO's text is not reproduced. Status is computed from the NIST SP 800-53 controls each ISO control maps to.$(SourceNote 'ISO27001')`n" +
        "Annex A: $(StatusSummary $annex).`n"
    foreach ($grp in ($annex | Group-Object Group)) {
        $md += "`n## $($grp.Name)`n`n| Control | Applicable | Status | Implemented by | Justification |`n|---|---|---|---|---|`n"
        foreach ($r in $grp.Group) {
            $why = if (@($r.Controls).Count) { Cell $r.Controls[0].Implementation } else { 'Included: required for the in-scope regulated data; implementation to be assessed.' }
            $md += "| **$($r.Id)** $(Cell $r.Title) | Yes | $($r.Status) | $(MetBy $r) | $why |`n"
        }
    }
    $md += "`n## Clauses 4-10: management system requirements`n`nNot part of the SoA proper, but every clause is mandatory; listed so the auditor sees the whole standard. Clauses: $(StatusSummary $clauses).`n`n| Clause | Status | Met by |`n|---|---|---|`n"
    foreach ($r in $clauses) { $md += "| **$($r.Id)** $(Cell $r.Title) | $($r.Status) | $(MetBy $r) |`n" }
    $md
}
function Gen-CsfProfile {
    $rows = @(FrameworkRows 'NIST-CSF')
    $names = @{ GV = 'Govern'; ID = 'Identify'; PR = 'Protect'; DE = 'Detect'; RS = 'Respond'; RC = 'Recover' }
    $md = "Current profile: the state of each of the **$($rows.Count) NIST CSF 2.0 subcategories** in this environment: $(StatusSummary $rows). Target profile: every subcategory **Implemented** (the environment is held to the standard of a certified system).$(SourceNote 'NIST-CSF')`n"
    foreach ($fn in 'GV', 'ID', 'PR', 'DE', 'RS', 'RC') {
        $sub = @($rows | Where-Object { $_.Id -like "$fn.*" })
        $md += "`n## $($names[$fn]) ($fn)`n`n"
        if (-not $sub.Count) { $md += "_No subcategories mapped yet._`n"; continue }
        $md += "| Subcategory | Current | Target | Met by |`n|---|---|---|---|`n"
        foreach ($r in $sub) { $md += "| **$($r.Id)** $(Cell $r.Title) | $($r.Status) | Implemented | $(MetBy $r) |`n" }
    }
    $md
}
function Gen-Ssp {
    # catalog control -> framework controls it helps meet, per framework (from the official crosswalks)
    $supports = @{}
    foreach ($fw in $data.Catalogs.Keys | Where-Object { $_ -ne 'NIST-800-53' }) {
        $supports[$fw] = @{}
        foreach ($r in FrameworkRows $fw) { foreach ($c in $r.Controls) { if (-not $supports[$fw].ContainsKey($c.Id)) { $supports[$fw][$c.Id] = @() }; $supports[$fw][$c.Id] += $r.Id } }
    }
    $n53 = @($data.Catalogs['NIST-800-53'].controls).Count
    $md = "System security plan for the system described in $(DocLink 'SYS-DESCRIPTION'). One section per NIST SP 800-53 Rev. 5 control this environment has assessed (**$(@($data.Controls).Count) of the $n53** active controls and enhancements). Each lists the ISO/IEC 27001, NIST CSF 2.0 and NIST SP 800-171 Rev. 3 controls it helps meet, from NIST's official crosswalks.`n"
    $sorted = $data.Controls | Sort-Object { [regex]::Replace($_.Id, '\d+', { param($m) $m.Value.PadLeft(3, '0') }) }
    foreach ($c in $sorted) {
        $md += "`n<h2 id=`"$($c.Id.ToLower())`">$($c.Id) - $($c.Title)</h2>`n`n"
        $md += "| | |`n|---|---|`n| Status | $($c.Status) |`n| Responsibility | $($c.Responsibility) |`n"
        foreach ($k in ($supports.Keys | Sort-Object)) { if ($supports[$k].ContainsKey($c.Id)) { $md += "| Supports $k | $($supports[$k][$c.Id] -join ', ') |`n" } }
        if ($c.ContainsKey('Mappings')) { $md += "| Author mappings | $((($c.Mappings.Keys | Sort-Object) | ForEach-Object { "$_`: $($c.Mappings[$_] -join ', ')" }) -join '; ') ($(Cell $c.MappingSource)) |`n" }
        $md += "`n**Implementation.** $($c.Implementation)`n`n**Evidence.** $((@($c.Evidence) | ForEach-Object { EvidenceLink $_ }) -join ' - ')`n"
        if ($c.ContainsKey('Gaps')) { $md += "`n**Open gaps.**`n`n" + (GapsTable ($gaps | Where-Object Control -eq $c.Id)) }
    }
    $md
}
function Gen-Poam {
    "Every known weakness, from the control catalog. Blockers: **Planned** (scheduled phase work, no cost), **Budget** (considered and priced; the planned action says what would be done), **Organizational** (needs a person or an agreement), **Technical**.`n`n" +
    (GapsTable ($gaps | Sort-Object Blocker, Id))
}
function Gen-Evidence {
    "| Control | Status | Evidence |`n|---|---|---|`n" +
    (($data.Controls | Sort-Object Id | ForEach-Object { "| $(CtlLink $_.Id) $(Cell $_.Title) | $($_.Status) | $((@($_.Evidence) | ForEach-Object { EvidenceLink $_ }) -join '<br>') |" }) -join "`n") + "`n"
}
function Gen-Inventory {
    if ($InventoryPath -and (Test-Path $InventoryPath)) {
        $items = Get-Content $InventoryPath -Raw | ConvertFrom-Json
        "Live inventory from Terraform state at commit ``$($commit.Substring(0,7))``: **$(@($items).Count) resources**.`n`n| Root | Type | Name | Location | Address |`n|---|---|---|---|---|`n" +
        (($items | Sort-Object root, type, name | ForEach-Object { "| $($_.root) | $($_.type) | $(Cell $_.name) | $($_.location) | ``$($_.address)`` |" }) -join "`n") + "`n"
    } else {
        $rows = foreach ($f in Get-ChildItem (Join-Path $root 'terraform') -Recurse -Filter *.tf | Where-Object { $_.FullName -notmatch '[\\/]\.terraform[\\/]' }) {
            foreach ($m in Select-String -Path $f.FullName -Pattern '^\s*resource\s+"([a-z0-9_]+)"\s+"([A-Za-z0-9_-]+)"') {
                [pscustomobject]@{ File = [IO.Path]::GetRelativePath($root, $f.FullName) -replace '\\', '/'; Type = $m.Matches[0].Groups[1].Value; Name = $m.Matches[0].Groups[2].Value }
            }
        }
        "> Built from the Terraform code (no state available to this build). The pipeline build adds each resource's real name and region from Terraform state.`n`n| Resource type | Terraform name | Defined in | Controls |`n|---|---|---|---|`n" +
        (($rows | Sort-Object File, Type | ForEach-Object { $t = $_.Type; "| $t | $($_.Name) | $($_.File) | $((($data.ResourceTypes | Where-Object Type -eq $t).Controls | ForEach-Object { CtlLink $_ }) -join ', ') |" }) -join "`n") + "`n"
    }
}
function Gen-Changelog {
    $lines = git -C $root log --first-parent --merges --format='%H|%cs|%s|%P' -n 300 2>$null
    if (-not $lines) { return '> Git history is not available to this build.' }
    $md = if ($public) { "Every change merged to ``main`` through a pull request (newest first). Each pull request's description, diff and dry run are kept in the project's private Azure DevOps repository.`n`n| Date | PR | Change | Commit |`n|---|---|---|---|`n" }
          else { "Every change merged to ``main`` through a pull request (newest first). Each links to its PR (description, diff, dry run) in Azure DevOps.`n`n| Date | PR | Change | Commit |`n|---|---|---|---|`n" }
    foreach ($l in $lines) {
        $h, $date, $subj, $parents = $l -split '\|', 4
        if ($subj -notmatch '^Merge pull request (\d+)') { continue }
        $n = $Matches[1]; $p2 = ($parents -split ' ')[1]
        $title = if ($p2) { git -C $root log -1 --format=%s $p2 2>$null } else { $subj }
        $pr = if ($public) { "#$n" } else { "[#$n]($RepoUrl/pullrequest/$n)" }
        $md += "| $date | $pr | $(Cell $title) | ``$($h.Substring(0,7))`` |`n"
    }
    $md
}
function Gen-Policy {
    if (-not ($PolicyResultsPath -and (Test-Path $PolicyResultsPath))) {
        return "> Azure Policy results are exported into this page by the pipeline's **Publish Evidence** stage after every deploy to main, and kept in the immutable evidence snapshots. This build had no access to Azure, so the page is empty here. Live results: Azure portal > Policy > Compliance.`n"
    }
    $r = Get-Content $PolicyResultsPath -Raw | ConvertFrom-Json
    $md = "Results of this project's Azure Policy assignments in subscription **$($r.subscription)**, exported **$($r.exportedAt)** for this snapshot. The ``Audit only`` assignments (compliance phase C2 and the data_classification audit) are report-only: they never deny or change anything; non-compliant results are triaged in phase C4 and recorded as gaps in $(DocLink 'GEN-POAM') or as accepted findings below. The deny guardrails assignment, if present, **blocks** any create or update that would break its rules, so it should always show zero non-compliant resources.`n`n" +
        "> **Correction (2026-10-27, showcase S-4c):** snapshots from 2026-10-05 to 2026-10-27 show 1 in every row's *Compliant resources*: the export counted the states, not the resources in them. The *Non-compliant* columns were always right. Those snapshots are write-once, so they keep the old figure; from 2026-10-27 the column is the real count.`n`n" +
        "| Assignment | Non-compliant resources | Compliant resources | Non-compliant policies |`n|---|---|---|---|`n" +
        (($r.assignments | ForEach-Object { "| $(Cell $_.displayName) | $($_.nonCompliantResources) | $($_.compliantResources) | $($_.nonCompliantPolicies) |" }) -join "`n") + "`n"
    foreach ($a in $r.assignments) {
        $md += "`n## $(Cell $a.displayName)`n`n"
        if (-not @($a.nonCompliant).Count) { $md += "No non-compliant resources.`n"; continue }
        $md += "| Policy | Framework sections | Non-compliant resources |`n|---|---|---|`n" +
            ((@($a.nonCompliant) | ForEach-Object { "| $(Cell $_.policy) | $(Cell ((@($_.sections) | Select-Object -Unique) -join ', ')) | $($_.resources) |" }) -join "`n") + "`n"
    }
    if (@($r.exemptions).Count) {
        $md += "`n## Accepted findings (exemptions)`n`nChecks the owner accepted, recorded as Azure Policy exemptions in ``terraform/shared/subscription/exemptions.tf`` (see $(DocLink 'REG-RISK-ACCEPT')). Their resources show as **Exempt** above, not as non-compliant. *Waiver*: the check is not met and the risk is accepted. *Mitigated*: its intent is met another way. Each one expires and is renewed only by a reviewed PR.`n`n" +
            "| Group | Category | Reason | Initiatives | Checks | Expires |`n|---|---|---|---|---|---|`n" +
            ((@($r.exemptions) | ForEach-Object { "| $(Cell ($_.group -replace '^[^:]+: ')) | $($_.category) | $(Cell $_.reason) | $(Cell (@($_.initiatives) -join ', ')) | $($_.checks) | $($_.expiresOn) |" }) -join "`n") + "`n"
    }
    $md
}
function Gen-Cis {
    "This catalog follows CIS Microsoft Azure Foundations Benchmark **v6.0.0**, plus the sections of the Database Services and Storage Services benchmarks (v2.0.0) for services this environment runs (IDs ``DB-`` and ``ST-``). Azure Policy cannot measure v6.0.0 yet: the report-only assignment ``pa-iaclab-audit-cis-azure-2-0-0`` measures the older Foundations v2.0.0 continuously (subscription scope; in the Azure portal: Policy > Compliance), and Microsoft's newest CIS initiative, v3.0.0, is published only in part. Those results are machine evidence for the many settings both editions share; each deploy's results are published in $(DocLink 'GEN-POLICY'). Below: every v6.0.0 recommendation, with the 800-53 controls CIS links it to through the CIS Controls.`n`n" +
    (Gen-FrameworkMatrix 'CIS-AZURE')
}

# ---- Authored documents: expand tokens ---------------------------------------
function Expand-Tokens([string] $md) {
    $md = [regex]::Replace($md, '\{\{link:([A-Za-z0-9.\-]+)\}\}', { param($m) DocLink $m.Groups[1].Value })
    $md = [regex]::Replace($md, '\{\{control:([A-Za-z0-9.\-()]+)\}\}', { param($m) ControlBlock $ctlById[$m.Groups[1].Value] })
    $md = $md.Replace('{{gaps-table}}', (GapsTable $gaps))
    if ($md.Contains('{{risk-register}}')) { $md = $md.Replace('{{risk-register}}', (RiskRegister)) }
    $md.Replace('{{accepted-risks}}', (GapsTable ($gaps | Where-Object { $_.Blocker -in 'Budget', 'Organizational' } | Sort-Object Blocker, Id)))
}

# ---- Pages from the repository's docs (showcase S-3b) --------------------------
# The architecture and operations overviews, the decision records and the
# stage designs become pages too. Every rendered page is known by its
# repository path, so a Markdown link to a file that is a page becomes a
# link to that page; a link to anything else becomes a plain reference
# (the site can't open the repository).
$pageByPath = @{}
foreach ($d in $data.Documents | Where-Object Type -eq 'Reference') { $pageByPath[$d.Source] = $d.Id }
foreach ($d in $data.Documents | Where-Object { $_.Type -notin 'Reference', 'Generated' }) { $pageByPath["compliance/documents/$($d.Source)"] = $d.Id }
$docPages = [Collections.Generic.List[object]]::new()
function Add-DocPage([string] $path, [string] $id, [string] $kind) {
    $pageByPath[$path] = $id
    $docPages.Add([pscustomobject]@{ Path = $path; Id = $id; Kind = $kind })
}
foreach ($n in 'architecture', 'operations') {
    if (Test-Path (Join-Path $root 'docs' "$n.md")) { Add-DocPage "docs/$n.md" $n.ToUpper() 'Overview' }
}
foreach ($f in Get-ChildItem (Join-Path $root 'docs' 'adr') -Filter *.md | Sort-Object Name) {
    if ($f.Name -eq 'README.md') { Add-DocPage 'docs/adr/README.md' 'ADR-INDEX' 'Decision records' }
    else { Add-DocPage "docs/adr/$($f.Name)" "ADR-$($f.Name.Substring(0, 4))" 'Decision record' }
}
foreach ($f in Get-ChildItem (Join-Path $root 'docs') -Filter 'design-*.md' | Sort-Object Name) {
    Add-DocPage "docs/$($f.Name)" ('DESIGN-' + ($f.BaseName -replace '^design-', '' -replace '-review-platform$', '').ToUpper()) 'Design'
}
# [text](relative/path#anchor) -> a page link, or "text (`path`)". Web links,
# in-page anchors and images are left alone.
function Fix-Links([string] $md, [string] $sourcePath) {
    $dir = Split-Path $sourcePath -Parent
    [regex]::Replace($md, '(?<!!)\[([^\]]+)\]\(([^)\s]+)\)', {
        param($m)
        $text = $m.Groups[1].Value; $target = $m.Groups[2].Value
        if ($target -match '^(https?:|mailto:|#)' -or $target -match '\.html(#|$)') { return $m.Value }
        $file, $anchor = $target -split '#', 2
        $full = [IO.Path]::GetFullPath((Join-Path $root $dir $file))
        $rel = [IO.Path]::GetRelativePath($root, $full) -replace '\\', '/'
        if ($pageByPath.ContainsKey($rel)) { return "[$text]($($pageByPath[$rel]).html$(if ($anchor) { "#$anchor" }))" }
        if ($text -eq $rel -or $text -eq "``$rel``") { return "``$rel``" }
        "$text (``$rel``)"
    })
}

# ---- HTML shell ----------------------------------------------------------------
# ---- Brand (brand/: the single source for colors and logos) -------------------
$brandDir = Join-Path $root 'brand'
$brand = Get-Content (Join-Path $brandDir 'colors.json') -Raw | ConvertFrom-Json
function BrandVars($c) {
    "--bg:$($c.page);--card:$($c.card);--fg:$($c.text);--muted:$($c.muted);--line:$($c.line);--accent:$($c.link);" +
    "--brand:$($c.brandBlue);--brand-tint:$($c.brandTint);--brand-gray:$($c.brandGray);--ok:$($c.ok);--part:$($c.partial);--no:$($c.no);" +
    "--logo-d:$($c.brandBlue);--logo-w:$($c.brandGray);--logo-rule:$($c.logoRule);--logo-name:$($c.logoName);--logo-sub:$($c.logoSub)"
}
$wordmark = (Get-Content (Join-Path $brandDir 'logo-wordmark.svg') -Raw) -replace '\r?\n', ''
$favicon = 'data:image/svg+xml,' + [Uri]::EscapeDataString(((Get-Content (Join-Path $brandDir 'logo-mark.svg') -Raw) -replace '\r?\n', ''))
$css = ":root{$(BrandVars $brand.light)}@media (prefers-color-scheme:dark){:root{$(BrandVars $brand.dark)}}" + @'
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.6 "Segoe UI",system-ui,-apple-system,Helvetica,Arial,sans-serif}
a{color:var(--accent)}a:hover{text-decoration-thickness:2px}.wrap{max-width:1100px;margin:0 auto;padding:0 16px}
.brandbar{background:var(--card);border-bottom:3px solid var(--brand)}.brandbar .wrap{display:flex;align-items:center;gap:16px;padding-top:10px;padding-bottom:10px;flex-wrap:wrap}
.brandbar .logo{display:block;line-height:0}.brandbar .logo svg{height:58px;width:auto}.brandbar .site{margin-left:auto;color:var(--muted);font-size:.9rem;letter-spacing:.03em}
.crumbs{padding-top:12px}main{max-width:1100px;margin:0 auto;padding:6px 16px 32px}
h1{font-size:1.65rem;font-weight:600;margin:.2em 0 .5em}h2{font-size:1.2rem;font-weight:600;margin-top:1.8em;padding-bottom:.25em;border-bottom:2px solid var(--brand-tint)}h3{font-size:1.05rem;font-weight:600}
.meta{color:var(--muted);font-size:.85rem}table{border-collapse:collapse;width:100%;margin:.8em 0;font-size:.88rem;display:block;overflow-x:auto}
th,td{border:1px solid var(--line);padding:6px 8px;text-align:left;vertical-align:top}th{background:var(--brand-tint)}td{background:var(--card)}
blockquote{margin:1em 0;padding:.6em 1em;border-left:4px solid var(--brand);background:var(--brand-tint)}code{font-size:.9em}
.grid{display:grid;grid-template-columns:minmax(220px,300px) 1fr;gap:16px}@media(max-width:760px){.grid{grid-template-columns:1fr}}
.fw{display:block;width:100%;text-align:left;margin:0 0 8px;padding:10px 12px;border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--fg);cursor:pointer;font:inherit}
.fw[aria-pressed=true]{border-color:var(--brand);box-shadow:0 0 0 2px var(--brand) inset}.fw small{display:block;color:var(--muted)}
.pill{display:inline-block;font-size:.75rem;padding:1px 8px;border-radius:99px;border:1px solid var(--line);background:var(--brand-tint);margin-right:4px}
.panel{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:12px 16px}.panel h2{margin-top:0}.doclist li{margin:.25em 0}figure.diagram{margin:1em 0}
footer{border-top:1px solid var(--line);margin-top:24px}footer .wrap{padding-top:12px;padding-bottom:20px;color:var(--muted);font-size:.85rem}
.shownav{display:flex;flex-wrap:wrap;gap:4px 18px;max-width:1100px;margin:0 auto;padding:8px 16px;font-size:.9rem}.shownav a{color:var(--fg);text-decoration:none}.shownav a:hover,.shownav a:focus{text-decoration:underline}
.strip{display:flex;flex-wrap:wrap;gap:4px 16px;max-width:1100px;margin:0 auto;padding:6px 16px;font-size:.85rem;background:var(--brand-tint);border-radius:6px}.strip .ok{color:var(--ok)}.strip .attn{color:var(--part)}.strip .bad{color:var(--no)}
'@
$passthrough = @'
<script>
// Pass the page's own query string (the auditor's time-limited access token) on to every relative link, once.
window.passToken=function(scope){var q=location.search;if(!q)return;(scope||document).querySelectorAll('a[href]:not([data-pt])').forEach(function(a){var h=a.getAttribute('href');a.setAttribute('data-pt','');if(/^(https?:|mailto:|#)/.test(h))return;var p=h.split('#');a.setAttribute('href',p[0]+(p[0].indexOf('?')<0?q:'&'+q.slice(1))+(p[1]?'#'+p[1]:''))})};
document.addEventListener('DOMContentLoaded',function(){passToken()});
</script>
'@
# The public edition has no access token to pass on: the same function,
# doing nothing, so the index's script is identical in both editions.
if ($public) { $passthrough = '<script>window.passToken=function(){};</script>' }
$siteLabel = if ($public) { 'Compliance evidence (public edition)' } else { 'Compliance evidence' }
$footerText = if ($public) {
    'DW Security Services, LLC is a fictional company, not affiliated with any real company of a similar name; its platform, controls and evidence are real, and all client data is synthetic. This public edition shows people and organizations by their roles and withholds IDs.'
} else { 'DW Security Services, LLC is a fictional company; its platform, controls and evidence are real.' }
# The publication filter's replacements, in order (public edition only).
function Publish([string] $html) {
    if (-not $public) { return $html }
    foreach ($r in $pub.Replace) { $html = [regex]::Replace($html, $r.Pattern, $r.With, [Text.RegularExpressions.RegexOptions]::Multiline) }
    $html
}
# The showcase's navigation (layout C, owner 2026-10-27; S-4c): the public
# edition is served by the review app, so its links are the app's own paths
# - the same bar as the app's pages (app/review/src/html.ts SHOWCASE_NAV).
# The marker is where the app puts the live posture strip, outside the
# page's hashed style and script blocks, so the page's policy is unchanged.
$showcaseNav = if ($public) {
    $links = @(@('/', 'Home'), @('/site/index.html', 'Compliance'), @('/site/docs/ARCHITECTURE.html', 'Architecture'), @('/site/docs/OPERATIONS.html', 'Operations'), @('/posture', 'Live posture'), @('/#review', 'Review platform')) | ForEach-Object { "<a href=`"$($_[0])`">$($_[1])</a>" }
    '<nav class="shownav" aria-label="Showcase">' + ($links -join '') + '</nav><!--posture-strip-->'
} else { '' }
function Page([string] $title, [string] $bodyHtml, [string] $back) {
    # $back is set on document pages (they live in docs/); the index has none
    $homeHref = if ($back) { '../index.html' } else { 'index.html' }
    $real = if ($back) { 'STMT-REAL-SIMULATED.html' } else { 'docs/STMT-REAL-SIMULATED.html' }
    "<!doctype html><html lang=`"en`"><head><meta charset=`"utf-8`"><meta name=`"viewport`" content=`"width=device-width,initial-scale=1`"><title>$([Net.WebUtility]::HtmlEncode($title)) &middot; DW Security Services</title><link rel=`"icon`" type=`"image/svg+xml`" href=`"$favicon`"><style>$css</style>$passthrough</head><body>" +
    "<header class=`"brandbar`"><div class=`"wrap`"><a class=`"logo`" href=`"$homeHref`" aria-label=`"DW Security Services compliance evidence: home`">$wordmark</a><span class=`"site`">$siteLabel</span></div></header>" +
    $showcaseNav +
    "<div class=`"wrap crumbs`">$back<div class=`"meta`">Commit $($commit.Substring(0, [Math]::Min(7, $commit.Length))) - generated $stamp</div></div><main>$bodyHtml</main>" +
    "<footer><div class=`"wrap`">$footerText <a href=`"$real`">What is real and what is simulated</a></div></footer></body></html>"
}

# ---- Build -------------------------------------------------------------------
if (Test-Path $OutDir) { Get-ChildItem $OutDir -Force | Remove-Item -Recurse -Force }  # empty it (the folder itself may be in use)
New-Item -ItemType Directory -Force -Path (Join-Path $OutDir 'docs') | Out-Null

foreach ($doc in $data.Documents) {
    if ($doc.Id -in $omit) { continue }
    switch ($doc.Type) {
        'Generated' {
            $g, $arg = $doc.Source -split ':', 2
            $md = switch ($g) {
                'SoA' { Gen-SoA }; 'Inventory' { Gen-Inventory }; 'Poam' { Gen-Poam }; 'Changelog' { Gen-Changelog }
                'Evidence' { Gen-Evidence }; 'Ssp' { Gen-Ssp }; 'CsfProfile' { Gen-CsfProfile }; 'Cis' { Gen-Cis }
                'Policy' { Gen-Policy }
                'FrameworkMatrix' { Gen-FrameworkMatrix $arg }
            }
            $md = "# $($doc.Title)`n`n> **Generated** on every merge from the control catalog, the Terraform code and git history. Never edited by hand.`n`n" + $md
        }
        'Reference' { $md = Fix-Links (Get-Content (Join-Path $root $doc.Source) -Raw) $doc.Source }
        default     { $md = Fix-Links (Expand-Tokens (Get-Content (Join-Path $root 'compliance' 'documents' $doc.Source) -Raw)) "compliance/documents/$($doc.Source)" }
    }
    $usedBy = @($data.Frameworks | Where-Object { $_.Documents -contains $doc.Id } | ForEach-Object { $_.Id })
    $meta = "<p class=`"meta`"><b>$($doc.Id)</b> - $($doc.Type) - owner: $($doc.Owner) - review: $($doc.Review)" +
            $(if ($usedBy) { " - used by: $($usedBy -join ', ')" } else { '' }) + '</p>'
    $html = $meta + (ConvertFrom-Markdown -InputObject $md).Html
    Set-Content -Path (Join-Path $OutDir 'docs' "$($doc.Id).html") -Value (Publish (Page "$($doc.Title) ($($doc.Id))" $html '<a href="../index.html">&larr; All frameworks</a>')) -Encoding utf8
}

# The architecture and operations pages (showcase S-3b): Markdown from docs/,
# token-expanded like authored documents, so they can link and quote the
# catalog ({{link:...}}).
foreach ($p in $docPages) {
    $md = Fix-Links (Expand-Tokens (Get-Content (Join-Path $root $p.Path) -Raw)) $p.Path
    $title = if ($md -match '(?m)^#\s+(.+)$') { $Matches[1].Trim() } else { $p.Id }
    $html = "<p class=`"meta`"><b>$($p.Id)</b> - $($p.Kind) - from ``$($p.Path)``, changed only by pull request</p>" + (ConvertFrom-Markdown -InputObject $md).Html
    Set-Content -Path (Join-Path $OutDir 'docs' "$($p.Id).html") -Value (Publish (Page $title $html '<a href="../index.html">&larr; Home</a>')) -Encoding utf8
}

# Index: all data inline, rendered client-side; #<framework id> deep-links.
$fwData = foreach ($fw in $data.Frameworks) {
    $rows = @(FrameworkRows $fw.Id)
    [ordered]@{
        id = $fw.Id; name = $fw.Name; kind = $fw.Kind; publisher = $fw.Publisher; license = $fw.License; policy = $fw.Policy
        full = [bool] $data.Catalogs[$fw.Id]
        edition = $(if ($data.Catalogs[$fw.Id]) { $e = $data.Catalogs[$fw.Id].edition; [ordered]@{ current = [bool] $e.current; latest = $e.latest } })
        mapped = $rows.Count
        assessed = @($rows | Where-Object Status -ne 'Not assessed').Count
        implemented = @($rows | Where-Object Status -in 'Implemented', 'Inherited').Count
        gaps = @($gaps | Where-Object { $_.RequiredBy -contains $fw.Id }).Count
        docs = @($fw.Documents | Where-Object { $_ -notin $omit } | ForEach-Object { [ordered]@{ id = $_; title = $docById[$_].Title; type = $docById[$_].Type } })
    }
}
$json = [ordered]@{ frameworks = @($fwData); commit = $commit; stamp = $stamp; docs = @($data.Documents | Where-Object { $_.Id -notin $omit } | ForEach-Object { [ordered]@{ id = $_.Id; title = $_.Title; type = $_.Type } }) } | ConvertTo-Json -Depth 6 -Compress
$json = $json -replace '</', '<\/'
$indexBody = @"
<h1>Compliance evidence</h1>
<p class="meta">New here? Start with <a href="docs/STMT-REAL-SIMULATED.html">What is real and what is simulated</a>.</p>$(if ($public) { '<p class="meta"><b>Public edition.</b> The same documents as the audit record, built from the same commit, with people and organizations shown by their roles, Azure IDs withheld, licensed control titles left out and links into the private repository shown as plain references.</p>' })
$(if ($docPages.Count) { '<p><b>Architecture and operations:</b> ' + (($docPages | Where-Object Kind -in 'Overview', 'Decision records', 'Design' | ForEach-Object { "<a href=`"docs/$($_.Id).html`">$([Net.WebUtility]::HtmlEncode(($_.Id -replace '^ADR-INDEX$', 'Decision records' -replace '^DESIGN-', 'Design: ').Replace('ARCHITECTURE', 'Architecture').Replace('OPERATIONS', 'Operations')))</a>" }) -join ' - ') + '</p>' })
<p>Choose the framework being audited to see every document that supports it. Everything here is generated from the environment's source repository on each merged pull request; nothing is maintained by hand.</p>
<div class="grid"><nav id="fws" aria-label="Frameworks"></nav><section class="panel" id="panel" aria-live="polite"></section></div>
<script>
var D=$json;
var nav=document.getElementById('fws'),panel=document.getElementById('panel');
function esc(s){return String(s==null?'':s).replace(/[&<>"]/g,function(c){return{'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]})}
function show(id){var f=D.frameworks.filter(function(x){return x.id===id})[0]||D.frameworks[0];
 Array.prototype.forEach.call(nav.children,function(b){b.setAttribute('aria-pressed',b.dataset.id===f.id)});
 var byType={};f.docs.forEach(function(d){(byType[d.type]=byType[d.type]||[]).push(d)});
 var h='<h2>'+esc(f.name)+'</h2><p class="meta">'+esc(f.kind)+' - '+esc(f.publisher)+' - '+esc(f.license)+(f.policy?' - measured by Azure Policy: '+esc(f.policy):'')+'</p>'+
  '<p>'+(f.full?'<span class="pill">'+f.mapped+' controls (full list)</span><span class="pill">'+f.assessed+' assessed</span>':'<span class="pill">'+f.mapped+' controls mapped so far</span>')+'<span class="pill">'+f.implemented+' implemented or inherited</span><span class="pill">'+f.gaps+' open gaps</span>'+
  (f.edition?(f.edition.current?'<span class="pill">current edition</span>':'<span class="pill" title="'+esc(f.edition.latest)+'">superseded edition</span>'):'')+'</p>';
 Object.keys(byType).forEach(function(t){h+='<h3>'+esc(t)+'</h3><ul class="doclist">'+byType[t].map(function(d){return '<li><a href="docs/'+esc(d.id)+'.html">'+esc(d.title)+'</a> <span class="meta">'+esc(d.id)+'</span></li>'}).join('')+'</ul>'});
 panel.innerHTML=h;passToken(panel);if(location.hash!=='#'+f.id)history.replaceState(null,'',location.search+'#'+f.id)}
D.frameworks.forEach(function(f){var b=document.createElement('button');b.className='fw';b.dataset.id=f.id;b.innerHTML=esc(f.name)+'<small>'+esc(f.kind)+' - '+f.gaps+' open gaps</small>';b.onclick=function(){show(f.id)};nav.appendChild(b)});
show(decodeURIComponent(location.hash.slice(1)));
</script>
"@
Set-Content -Path (Join-Path $OutDir 'index.html') -Value (Publish (Page 'Compliance evidence' $indexBody '')) -Encoding utf8
Write-Host "Built the $($Edition.ToLower()) edition: $(@($data.Documents | Where-Object { $_.Id -notin $omit }).Count) documents + index.html in $OutDir"
