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
