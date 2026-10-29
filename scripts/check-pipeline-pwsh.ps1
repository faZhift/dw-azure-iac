# Parses every inline PowerShell step ("- pwsh: |") in azure-pipelines.yml
# with PowerShell's own parser, so a syntax error fails Validate on the pull
# request instead of the step itself, mid-deploy. Added after deploy
# #20261027.9: "...stored in $account: the app..." - PowerShell reads
# "$account:" as a scope-qualified variable name - stopped Publish
# Evidence's new upload step; the scripts outside the pipeline file were
# all tested, the inline ones were never parsed. Parse only: nothing runs.
#
#   pwsh -NoProfile -File scripts/check-pipeline-pwsh.ps1

[CmdletBinding()]
param([string] $Path = 'azure-pipelines.yml')

$lines = Get-Content -LiteralPath $Path
$steps = 0; $failed = 0
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -notmatch '^\s*- pwsh: \|\s*$') { continue }
    # The block: every following line indented at least as deep as its
    # first line (blank lines included), as YAML reads a literal block.
    $j = $i + 1
    while ($j -lt $lines.Count -and -not $lines[$j].Trim()) { $j++ }
    $start = $j
    $indent = $lines[$j].Length - $lines[$j].TrimStart().Length
    $body = while ($j -lt $lines.Count -and (-not $lines[$j].Trim() -or ($lines[$j].Length - $lines[$j].TrimStart().Length) -ge $indent)) {
        $lines[$j].Substring([Math]::Min($indent, $lines[$j].Length)); $j++
    }
    # Azure Pipelines expands ${{ }} template expressions before PowerShell
    # sees the script; a stand-in keeps the parse honest. $(name) macros
    # parse as PowerShell subexpressions, so they stay.
    $script = ($body -join "`n") -replace '\$\{\{[^}]*\}\}', 'x'
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($script, [ref]$tokens, [ref]$errors)
    foreach ($e in $errors) {
        Write-Host "##vso[task.logissue type=error]${Path} line $($start + $e.Extent.StartLineNumber): $($e.Message)"
        $failed++
    }
    $steps++
    $i = $j - 1
}
if (-not $steps) { Write-Host "##vso[task.logissue type=error]No inline PowerShell steps found in ${Path}: the check proves nothing."; exit 1 }
if ($failed) { exit 1 }
Write-Host "Every inline PowerShell step parses: $steps steps in $Path."
