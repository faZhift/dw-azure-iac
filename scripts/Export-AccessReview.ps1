# The quarterly access review (procedure: compliance/documents/policy-access-control.md).
# Lists every Azure role assignment on this subscription and everything in
# it, including those inherited from above (management groups), so the
# owner can confirm each one is still needed. Read-only: it only lists.
# Prints a Markdown table for the review's PR; privileged roles first.
#
#   pwsh -NoProfile -File scripts/Export-AccessReview.ps1
#
# People by sign-in name WITHOUT the domain (WATSOND4, not an email
# address); service principals by display name; an identity Azure can no
# longer resolve (deleted) shows as its object ID - a sign the assignment
# should be removed. Identical rows (the same assignment reported twice)
# are listed once.

$ErrorActionPreference = 'Stop'
$sub = az account show --query '{id:id, name:name}' -o json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'az account show failed - run az login first.' }

$all = az role assignment list --all --include-inherited --query '[].{principal:principalName, id:principalId, type:principalType, role:roleDefinitionName, scope:scope}' -o json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'az role assignment list failed.' }

$privileged = @('Owner', 'User Access Administrator', 'Role Based Access Control Administrator', 'Contributor')
function Short-Scope([string] $scope) {
    $s = $scope -replace "^/subscriptions/$($sub.id)", '(subscription)'
    $s = $s -replace '/providers/Microsoft\.[A-Za-z]+/', '/'
    $s -replace '/resourceGroups/', '/'
}
function Who($a) {
    if ($a.principal) { ($a.principal -split '@')[0] } else { "$($a.id) (unresolved - deleted identity?)" }
}
$all = @($all | Sort-Object principal, id, role, scope -Unique)

"Access review, $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')) (UTC), subscription $($sub.name)"
''
"$(@($all).Count) role assignments; privileged roles first."
''
'| Who | Type | Role | Scope | Privileged |'
'|---|---|---|---|---|'
$all | Sort-Object @{ e = { $_.role -notin $privileged } }, role, scope | ForEach-Object {
    "| $(Who $_) | $($_.type) | $($_.role) | $(Short-Scope $_.scope) | $(if ($_.role -in $privileged) { 'yes' } else { '' }) |"
}

# ---- Azure DevOps --------------------------------------------------------------
# Microsoft's Azure DevOps SOC 2 report names one complementary user entity
# control: the customer supervises who can reach its Azure DevOps data
# (repository, pipelines, Library). So the review covers it too: who is in
# each project group and the organization's Project Collection
# Administrators, and, for each Library variable group, whether every
# pipeline may use it and which checks guard it (e.g. Branch control:
# refs/heads/main only). Read-only; names without the domain, no values.
$org = 'https://dev.azure.com/ETSU-WATSOND4'
$project = 'dw-azure-iac'
$ado = '499b84ac-1321-427f-aa17-267ca6975798'  # Azure DevOps resource, for az rest
$groups = @((az devops security group list --org $org --scope organization -o json | ConvertFrom-Json).graphGroups | Where-Object displayName -eq 'Project Collection Administrators')
$groups += @((az devops security group list --org $org --project $project -o json | ConvertFrom-Json).graphGroups)
if ($LASTEXITCODE -ne 0) { throw 'az devops security group list failed (needs the azure-devops CLI extension).' }
''
"Azure DevOps ($project): $(@($groups).Count) groups."
''
'| Group | Members |'
'|---|---|'
foreach ($g in $groups | Sort-Object displayName) {
    $m = az devops security group membership list --id $g.descriptor --org $org -o json | ConvertFrom-Json
    # An empty group comes back as an empty list, not an object of members.
    $members = if ($m -and $m -isnot [array]) { @($m.PSObject.Properties.Value) } else { @() }
    $names = @(foreach ($v in $members) {
        $n = if ($v.principalName) { $v.principalName } elseif ($v.displayName) { $v.displayName } else { '?' }
        ($n -split '@')[0]
    }) | Sort-Object -Unique
    "| $($g.displayName) | $(if ($names) { $names -join ', ' } else { '(none)' }) |"
}
$vgs = az pipelines variable-group list --org $org --project $project -o json | ConvertFrom-Json
$projectId = az devops project show --project $project --org $org --query id -o tsv
''
'| Library variable group | Every pipeline allowed? | Checks |'
'|---|---|---|'
foreach ($vg in $vgs | Sort-Object name) {
    $perm = az rest --method get --resource $ado --uri "$org/$project/_apis/pipelines/pipelinePermissions/variablegroup/$($vg.id)?api-version=7.1-preview.1" -o json | ConvertFrom-Json
    # Query parameters passed separately: az is a .cmd on Windows, where '&' in a URL ends the command.
    $checks = az rest --method get --resource $ado --uri "$org/$project/_apis/pipelines/checks/configurations" --url-parameters resourceType=variablegroup "resourceId=$($vg.id)" '$expand=settings' api-version=7.1-preview.1 -o json | ConvertFrom-Json
    $list = @($checks.value | ForEach-Object {
        $s = $_.settings
        # The API names every task-based check "Task Check"; the definition says which one it is.
        if ($s.definitionRef.name -eq 'evaluatebranchProtection') {
            $verify = if ($s.inputs.ensureProtectionOfBranch -eq 'true') { 'yes' } else { 'NO' }
            $unknown = if ($s.inputs.allowUnknownStatusBranch -eq 'true') { 'YES' } else { 'no' }
            "Branch control: $($s.inputs.allowedBranches) (branch protection verified: $verify; unknown status allowed: $unknown)"
        } elseif ($s.displayName) { "$($_.type.name): $($s.displayName)" } else { $_.type.name }
    })
    "| $($vg.name) | $(if ($perm.allPipelines.authorized) { 'yes' } else { "no ($(@($perm.pipelines).Count) authorized)" }) | $(if ($list) { $list -join '; ' } else { '(none)' }) |"
}
