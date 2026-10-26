# The leak check of the public edition (AC-22; showcase design section 5).
# Fails - exit 1 - if any page of a public build contains what must never
# be published. Fail-closed: a new document that mentions something the
# publication filter doesn't know stops the build until the filter or the
# document is fixed in a reviewed PR.
#
#   pwsh -NoProfile -File compliance/tools/Test-PublicEdition.ps1 -SiteDir <public build>
#
# Checks, case-insensitively, on every file:
#   - the Block patterns in compliance/publication.psd1;
#   - every GUID (tenant, subscription, object and other Azure IDs);
#   - every email address outside the reserved example domains;
#   - every phone number outside 555-0100..0199 (the synthetic range);
#   - every public IPv4 address that is not a framework control ID
#     (CIS 2.1.1.1 and PCI DSS 1.2.3.4 look like addresses);
#   - the exact values of the contacts group's secrets, read from the
#     environment the pipeline maps them into: PUBLIC_CHECK_ADMIN_IP,
#     PUBLIC_CHECK_AUDITOR_IPS, PUBLIC_CHECK_EMAILS, PUBLIC_CHECK_PHONE
#     (comma- or space-separated). A variable that is unset, or arrives as
#     the literal $(NAME) of a missing secret, is skipped with a warning.
# A hit is reported by file, line and rule - never by the matched text, so
# the check itself can't leak a secret into a log.

[CmdletBinding()]
param([Parameter(Mandatory)] [string] $SiteDir)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Compliance.psm1') -Force
$data = Import-ComplianceData
$pub = Import-PowerShellDataFile (Join-Path $data.RepoRoot 'compliance' 'publication.psd1')
$ci = [Text.RegularExpressions.RegexOptions]::IgnoreCase

# Framework control IDs that look like IPv4 addresses are not addresses.
$controlIds = [Collections.Generic.HashSet[string]]::new()
foreach ($cat in $data.Catalogs.Values) {
    foreach ($c in @($cat.controls)) { [void] $controlIds.Add(($c.id -replace '^(DB|ST)-', '')) }
}

$rules = [Collections.Generic.List[object]]::new()
foreach ($b in $pub.Block) { $rules.Add(@{ Name = $b.Name; Regex = [regex]::new($b.Pattern, $ci); Test = $null }) }
$rules.Add(@{ Name = 'GUID (an Azure ID)'; Regex = [regex]::new('\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b', $ci); Test = $null })
$rules.Add(@{ Name = 'email address'; Regex = [regex]::new('[a-z0-9._%+-]+@([a-z0-9-]+\.)+[a-z]{2,}', $ci)
              Test = { param($v) $v -notmatch '@(example\.(com|org|net)|([a-z0-9-]+\.)*example)$' } })
$rules.Add(@{ Name = 'phone number'; Regex = [regex]::new('(?<!\d)(\(?\d{3}\)?[-. ]?)\d{3}[-. ]\d{4}(?!\d)', $ci)
              Test = { param($v) $v -notmatch '555[-. ]01\d\d$' } })
$rules.Add(@{ Name = 'public IPv4 address'; Regex = [regex]::new('(?<![\w.-])(?:\d{1,3}\.){3}\d{1,3}(?![\w.-])', $ci)
              Test = {
                  param($v)
                  $ip = $null
                  if (-not [Net.IPAddress]::TryParse($v, [ref] $ip)) { return $false }
                  $o = $ip.GetAddressBytes()
                  $private = $o[0] -eq 10 -or ($o[0] -eq 172 -and $o[1] -ge 16 -and $o[1] -le 31) -or ($o[0] -eq 192 -and $o[1] -eq 168) -or $o[0] -eq 127
                  $documentation = "$($o[0]).$($o[1]).$($o[2])" -in '192.0.2', '198.51.100', '203.0.113'
                  -not ($private -or $documentation -or $controlIds.Contains($v))
              } })

$secretNames = 'PUBLIC_CHECK_ADMIN_IP', 'PUBLIC_CHECK_AUDITOR_IPS', 'PUBLIC_CHECK_EMAILS', 'PUBLIC_CHECK_PHONE'
foreach ($n in $secretNames) {
    $raw = [Environment]::GetEnvironmentVariable($n)
    if (-not $raw -or $raw -match '^\$\(') { Write-Host "##vso[task.logissue type=warning]$n is not set: its values were not checked."; continue }
    foreach ($v in @($raw -split '[,;\s]+' | Where-Object { $_ -and $_ -ne 'none' })) {
        $v = $v -replace '/\d+$', ''   # an address may carry its prefix length
        $rules.Add(@{ Name = "a secret value ($n)"; Regex = [regex]::new([regex]::Escape($v), $ci); Test = $null; Secret = $true })
    }
}

# Whole files, not lines: a name can break across lines ("East\nTennessee"),
# and the patterns use \s+ to follow it. The line number comes from the
# match's position.
$hits = 0
foreach ($file in Get-ChildItem -LiteralPath $SiteDir -Recurse -File) {
    $rel = [IO.Path]::GetRelativePath($SiteDir, $file.FullName) -replace '\\', '/'
    $text = [IO.File]::ReadAllText($file.FullName)
    foreach ($r in $rules) {
        foreach ($m in $r.Regex.Matches($text)) {
            if ($r.Test -and -not (& $r.Test $m.Value)) { continue }
            $hits++
            $line = 1 + ($text.Substring(0, $m.Index).Split("`n").Count - 1)
            Write-Host "##vso[task.logissue type=error]$rel line ${line}: $($r.Name)"
        }
    }
}
if ($hits) { Write-Host "##vso[task.logissue type=error]$hits item(s) that must not be published: fix compliance/publication.psd1 or the document."; exit 1 }
Write-Host "Public edition clean: $(@(Get-ChildItem -LiteralPath $SiteDir -Recurse -File).Count) files, $($rules.Count) rules, no hit."
