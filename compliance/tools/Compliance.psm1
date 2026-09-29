# Shared loader for the compliance registries. PowerShell 7+ (the agent
# and the owner's PC both have it). No external modules.

Set-StrictMode -Version Latest

$script:ValidStatus = @('Implemented', 'Partially implemented', 'Planned', 'Risk accepted', 'Inherited', 'Not applicable')
$script:ValidResponsibility = @('Customer', 'Shared', 'Inherited')
$script:ValidBlocker = @('Budget', 'Organizational', 'Planned', 'Technical')
$script:ValidDocType = @('Policy', 'Standard', 'Procedure', 'Plan', 'Register', 'Record', 'Statement', 'Description', 'Generated', 'Reference')
$script:Generators = @('SoA', 'Inventory', 'Poam', 'Changelog', 'Evidence', 'Ssp', 'CsfProfile', 'Cis')   # plus FrameworkMatrix:<Id>

function Get-RepoRoot {
    (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
}

function Import-ComplianceData {
    [CmdletBinding()]
    param([string] $RepoRoot = (Get-RepoRoot))

    $c = Join-Path $RepoRoot 'compliance'
    $controls = @()
    foreach ($f in Get-ChildItem (Join-Path $c 'controls') -Filter *.psd1 | Sort-Object Name) {
        foreach ($ctl in (Import-PowerShellDataFile $f.FullName).Controls) {
            $ctl['File'] = "compliance/controls/$($f.Name)"
            $controls += $ctl
        }
    }
    [pscustomobject]@{
        RepoRoot      = $RepoRoot
        Frameworks    = (Import-PowerShellDataFile (Join-Path $c 'frameworks.psd1')).Frameworks
        Documents     = (Import-PowerShellDataFile (Join-Path $c 'documents.psd1')).Documents
        Controls      = $controls
        ResourceTypes = (Import-PowerShellDataFile (Join-Path $c 'resource-map.psd1')).ResourceTypes
    }
}

# Resource types declared anywhere under terraform/ (provider caches excluded).
function Get-TerraformResourceTypes {
    param([string] $RepoRoot = (Get-RepoRoot))
    Get-ChildItem (Join-Path $RepoRoot 'terraform') -Recurse -Filter *.tf |
        Where-Object { $_.FullName -notmatch '[\\/]\.terraform[\\/]' } |
        ForEach-Object { Select-String -Path $_.FullName -Pattern '^\s*resource\s+"([a-z0-9_]+)"' -AllMatches } |
        ForEach-Object { $_.Matches.Groups[1].Value } |
        Sort-Object -Unique
}

# Every gap in the catalog, flattened, with the control it belongs to.
function Get-ComplianceGaps {
    param($Data)
    foreach ($ctl in $Data.Controls) {
        if ($ctl.ContainsKey('Gaps')) {
            foreach ($g in $ctl.Gaps) {
                [pscustomobject]@{
                    Id = $g.Id; Control = $ctl.Id; ControlTitle = $ctl.Title
                    Description = $g.Description; Blocker = $g.Blocker; Cost = $g.Cost
                    RequiredBy = @($g.RequiredBy); Remediation = $g.Remediation
                }
            }
        }
    }
}

Export-ModuleMember -Function Get-RepoRoot, Import-ComplianceData, Get-TerraformResourceTypes, Get-ComplianceGaps -Variable ValidStatus, ValidResponsibility, ValidBlocker, ValidDocType, Generators
