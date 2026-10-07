# The monthly update review (procedure: compliance/documents/procedure-vulnerability.md).
# Compares what this repository pins with the newest release of each tool:
# Terraform (pipeline variable terraformVersion), every provider in the
# .terraform.lock.hcl files, and Checkov (checkovVersion). Read-only: it
# only reads the repository and public release metadata (HashiCorp
# checkpoint, the Terraform Registry, PyPI). Prints a Markdown table for the
# review's PR.
#
#   pwsh -NoProfile -File scripts/Get-UpdateReport.ps1
#
# A newer release is not an instruction to upgrade: read its release notes
# first. Security fixes are upgraded promptly; other releases wait at least
# 7 days (the same cool-down the Checkov pin uses) and go through the
# normal PR dry run.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$pipeline = Get-Content -Raw (Join-Path $repo 'scripts/generate-pipeline.py')
$pinned = @{
    terraform = [regex]::Match($pipeline, 'terraformVersion: "([^"]+)"').Groups[1].Value
    checkov   = [regex]::Match($pipeline, 'checkovVersion: "([^"]+)"').Groups[1].Value
}

# Providers: name -> the set of versions locked across all roots.
$providers = @{}
foreach ($lock in Get-ChildItem -Path (Join-Path $repo 'terraform') -Recurse -Force -Filter '.terraform.lock.hcl' |
        Where-Object { $_.FullName -notmatch '[\\/]\.terraform[\\/]' }) {
    $text = Get-Content -Raw $lock.FullName
    foreach ($m in [regex]::Matches($text, 'provider "registry\.terraform\.io/([^"]+)" \{\s*version\s*=\s*"([^"]+)"')) {
        $name = $m.Groups[1].Value
        if (-not $providers.ContainsKey($name)) { $providers[$name] = [System.Collections.Generic.SortedSet[string]]::new() }
        [void]$providers[$name].Add($m.Groups[2].Value)
    }
}

function Get-Age([datetime] $released) { [int]((Get-Date).ToUniversalTime() - $released.ToUniversalTime()).TotalDays }

$rows = @()
$tf = Invoke-RestMethod 'https://checkpoint-api.hashicorp.com/v1/check/terraform'
$rows += [pscustomobject]@{ Tool = 'Terraform'; Pinned = $pinned.terraform; Latest = $tf.current_version
    Released = ([datetimeoffset]::FromUnixTimeSeconds($tf.current_release).UtcDateTime) }

foreach ($name in $providers.Keys | Sort-Object) {
    $v = Invoke-RestMethod "https://registry.terraform.io/v1/providers/$name"
    # A new MAJOR version has breaking changes, and the roots' "~> N.0"
    # constraints keep it out: say which is the newest of the pinned major.
    $major = (@($providers[$name])[-1] -split '\.')[0]
    $sameMajor = @((Invoke-RestMethod "https://registry.terraform.io/v1/providers/$name/versions").versions.version |
        Where-Object { $_ -match "^$major\.\d+\.\d+$" } | Sort-Object { [version]$_ })[-1]
    $rows += [pscustomobject]@{ Tool = "provider $name"; Pinned = ($providers[$name] -join ', '); Latest = $v.version
        Released = [datetime]$v.published_at; NewestSameMajor = $sameMajor }
}

$ck = Invoke-RestMethod 'https://pypi.org/pypi/checkov/json'
$rows += [pscustomobject]@{ Tool = 'Checkov'; Pinned = $pinned.checkov; Latest = $ck.info.version
    Released = [datetime]($ck.urls[0].upload_time_iso_8601) }

"Update review, $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')) (UTC)"
''
'| Tool | Pinned here | Newest release | Released | Status |'
'|---|---|---|---|---|'
foreach ($r in $rows) {
    $age = Get-Age $r.Released
    $pinnedMajor = (@($r.Pinned -split ', ')[-1] -split '\.')[0]
    $status = if (@($r.Pinned -split ', ') -contains $r.Latest) { 'current' }
              elseif (($r.Latest -split '\.')[0] -ne $pinnedMajor) {
                  $same = if ($r.NewestSameMajor) { "; newest $pinnedMajor.x is $($r.NewestSameMajor)$(if (@($r.Pinned -split ', ') -contains $r.NewestSameMajor) { ' (pinned: current)' })" } else { '' }
                  "new MAJOR version (breaking changes): plan a migration$same"
              }
              elseif ($age -lt 7) { "newer release is $age day(s) old: wait for the 7-day cool-down" }
              else { 'newer release available: read its release notes' }
    "| $($r.Tool) | $($r.Pinned) | $($r.Latest) | $($r.Released.ToString('yyyy-MM-dd')) | $status |"
}
