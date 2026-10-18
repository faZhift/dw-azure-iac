<#
.SYNOPSIS
    Stage 07 (ADR-0014): load each live matter's synthetic documents into
    its container, prove that Azure enforces each legal hold, and check the
    holds match the register.

.DESCRIPTION
    Runs as the pipeline identity on a pool agent (its role
    role-iaclab-matter-loader: read and create blobs only, in matter-*
    containers, under documents/ - tier 0, shared/identity).

    -Mode Load (after every deploy whose dev chain ran):
      1. For every matter in terraform/environments/<env>-matters.json that
         isn't disposed, uploads each file in its documents folder to
         documents/<file> in matter-<id> - only files that aren't there yet.
         A file that is there with different content fails the run:
         documents are never overwritten (design section 6.1).
      2. For every held matter, tries to overwrite one document with its
         own bytes. Azure must refuse it (the hold): if Azure accepts it,
         the hold is not enforced and the run fails - and nothing was
         changed, since the bytes were identical.
      3. Then the checks of -Mode CheckHolds and -Mode CheckDisposed.

    -Mode CheckHolds (read-only; also the nightly drift run, "Legal holds
    match the register"): every live matter's container exists, and its
    legal hold is exactly what the register says - on with the register's
    tag, or off. Azure stores hold tags in lower case, so tags are compared
    without regard to case. Terraform can't see this drift itself: a hold
    is an action (azapi_resource_action), not a resource it reads back.

    -Mode CheckDisposed (read-only; also the nightly drift run, "Closed
    matters are gone"): every disposed matter is crypto-shredded - its
    container deleted (a soft-deleted container, restorable for 7 days,
    is a warning until Azure removes it), its encryption scope disabled
    and its key deleted (soft-deleted in the vault until Azure purges it
    after 90 days - purge protection forbids an early purge). The
    matter's database rows follow with the app (PR 07-8).

.PARAMETER Environment
    dev or prod: the register terraform/environments/<env>-matters.json
    and the account stiaclabmatter<env>wus.
#>
param(
    [Parameter(Mandatory)][ValidateSet('dev', 'prod')][string]$Environment,
    [ValidateSet('Load', 'CheckHolds', 'CheckDisposed')][string]$Mode = 'Load'
)

$repo = Split-Path $PSScriptRoot -Parent
$register = Get-Content (Join-Path $repo "terraform/environments/$Environment-matters.json") -Raw | ConvertFrom-Json -AsHashtable
$account = "stiaclabmatter${Environment}wus"
# Dev's canary has its own data folder; prod's matters are the six
# client matters (app/review/data/README.md).
$dataDir = if ($Environment -eq 'dev') { 'app/review/data/dev' } else { 'app/review/data/matters' }
$problems = [System.Collections.Generic.List[string]]::new()

function Get-ContentMd5([string]$path) {
    [Convert]::ToBase64String([System.Security.Cryptography.MD5]::HashData([IO.File]::ReadAllBytes($path)))
}

$live = @($register.matters.Keys | Sort-Object | Where-Object { $register.matters[$_].status -ne 'disposed' })
$disposed = @($register.matters.Keys | Sort-Object | Where-Object { $register.matters[$_].status -eq 'disposed' })
$resourceGroup = "rg-iaclab-$Environment-wus"
$vault = "kv-iaclab-keys-$Environment-wus"

if ($Mode -eq 'Load') {
    foreach ($id in $live) {
        $matter = $register.matters[$id]
        $container = "matter-$id"
        $source = Join-Path $repo "$dataDir/$id/documents"
        $files = @(Get-ChildItem $source -File -ErrorAction SilentlyContinue | Sort-Object Name)
        if (-not $files) { $problems.Add("$id has no documents in $dataDir/$id/documents"); continue }

        # Names and Content-MD5 hashes only - listing never reads a document.
        $json = az storage blob list --auth-mode login --account-name $account --container-name $container --prefix documents/ --num-results '*' --query "[].{n:name, md5:properties.contentSettings.contentMd5}" -o json --only-show-errors
        if ($LASTEXITCODE) { $problems.Add("could not list $account/$container"); continue }
        $there = @{}
        foreach ($b in ($json | ConvertFrom-Json)) { $there[$b.n] = $b.md5 }

        $loaded = 0; $present = 0
        foreach ($f in $files) {
            $name = "documents/$($f.Name)"
            $md5 = Get-ContentMd5 $f.FullName
            if ($there.ContainsKey($name)) {
                if ($there[$name] -eq $md5) { $present++ }
                else { $problems.Add("$container/$name differs from the repository's copy - documents are never overwritten; a corrected document is a new file") }
                continue
            }
            # No --overwrite: if the file appeared since the listing, Azure
            # refuses the upload instead of replacing it. --content-md5 makes
            # Azure check the bytes arrived intact.
            az storage blob upload --auth-mode login --account-name $account --container-name $container --name $name --file $f.FullName --content-md5 $md5 --no-progress --only-show-errors -o none
            if ($LASTEXITCODE) { $problems.Add("upload failed: $container/$name") } else { $loaded++; Write-Host "loaded          $container/$name" }
        }
        $expected = @($files | ForEach-Object { "documents/$($_.Name)" })
        foreach ($n in @($there.Keys | Where-Object { $_ -notin $expected })) {
            Write-Host "##vso[task.logissue type=warning]$container/$n is not in the repository (the pipeline can't delete it - no delete in its role)."
        }
        Write-Host "$container`: $loaded loaded, $present already there, $($files.Count) in the repository."

        # The hold must be enforced by Azure, not just recorded. An
        # overwrite is a write the pipeline's role allows, so a refusal
        # here can only come from the hold.
        if ($matter.legal_hold.on) {
            $probe = $files[0]
            $out = az storage blob upload --auth-mode login --account-name $account --container-name $container --name "documents/$($probe.Name)" --file $probe.FullName --overwrite --no-progress --only-show-errors -o none 2>&1
            if ($LASTEXITCODE -eq 0) { $problems.Add("LEGAL HOLD NOT ENFORCED: Azure accepted an overwrite of $container/documents/$($probe.Name) (with identical bytes, so its content is unchanged)") }
            elseif ("$out" -match 'BlobImmutableDueToLegalHold|legal hold') { Write-Host "refused, as required: overwriting $container/documents/$($probe.Name) - Azure enforces the legal hold" }
            else { $problems.Add("overwrite probe on $container/documents/$($probe.Name): unexpected answer (not the legal hold's refusal): $("$out".Trim())") }
        }
    }
}

# ---- Every live matter's hold, as Azure Resource Manager reports it.
foreach ($id in @(if ($Mode -ne 'CheckDisposed') { $live })) {
    $hold = $register.matters[$id].legal_hold
    $container = "matter-$id"
    $json = az storage container-rm show --resource-group "rg-iaclab-$Environment-wus" --storage-account $account --name $container --query "{held: hasLegalHold, tags: legalHold.tags[].tag}" -o json --only-show-errors
    if ($LASTEXITCODE) { $problems.Add("$container could not be read (missing?) - the register says $id is $($register.matters[$id].status)"); continue }
    $actual = $json | ConvertFrom-Json
    $tags = @($actual.tags | Where-Object { $_ })
    if ($hold.on) {
        # -contains compares strings without regard to case.
        if (-not $actual.held -or $tags -notcontains $hold.tag) { $problems.Add("$container`: the register says legal hold ON (tag $($hold.tag)), Azure has hold=$($actual.held), tags [$($tags -join ', ')]") }
        else { Write-Host "hold matches    $container`: on, tag $($hold.tag)" }
    } else {
        if ($actual.held -or $tags) { $problems.Add("$container`: the register says no legal hold, Azure has hold=$($actual.held), tags [$($tags -join ', ')] - placed outside a PR?") }
        else { Write-Host "hold matches    $container`: off" }
    }
}

# ---- Every disposed matter is gone: container, scope, key.
foreach ($id in @(if ($Mode -ne 'CheckHolds') { $disposed })) {
    $container = "matter-$id"
    $scope = "matter$($id -replace '-', '')"
    $key = "key-matter-$id"

    $json = az storage container-rm list --resource-group $resourceGroup --storage-account $account --include-deleted --query "[?name=='$container'].{deleted: deleted, days: remainingRetentionDays}" -o json --only-show-errors
    if ($LASTEXITCODE) { $problems.Add("$account could not be listed (checking disposed $id)") }
    else {
        $found = @($json | ConvertFrom-Json)
        if (@($found | Where-Object { -not $_.deleted })) { $problems.Add("$container still exists - $id is disposed in the register") }
        elseif ($found) { Write-Host "##vso[task.logissue type=warning]$container is soft-deleted, restorable for $(($found | Select-Object -First 1).days) more day(s); Azure removes it after that." }
        else { Write-Host "gone            $container" }
    }

    $state = az storage account encryption-scope show --resource-group $resourceGroup --account-name $account --name $scope --query state -o tsv --only-show-errors
    if ($LASTEXITCODE) { $problems.Add("encryption scope $scope could not be read") }
    elseif ($state -ne 'Disabled') { $problems.Add("encryption scope $scope is $state - a disposed matter's scope must be Disabled") }
    else { Write-Host "disabled        scope $scope" }

    # Active key? Only Key Vault's own KeyNotFound code counts as gone: a
    # refusal (firewall, missing role) also says "Assignment: (not found)",
    # and must fail the check, never pass it.
    $out = az keyvault key show --vault-name $vault --name $key --query key.kid -o tsv --only-show-errors 2>&1
    if ($LASTEXITCODE -eq 0) { $problems.Add("key $key is still active in $vault - $id is disposed in the register") }
    elseif ("$out" -notmatch '\(KeyNotFound\)') { $problems.Add("key $key could not be checked (not a KeyNotFound answer): $(("$out" -split "`n")[0].Trim())") }
    else {
        $purge = az keyvault key show-deleted --vault-name $vault --name $key --query scheduledPurgeDate -o tsv --only-show-errors 2>&1
        if ($LASTEXITCODE -eq 0) { Write-Host "deleted         key $key (soft-deleted; Azure purges it on $purge)" }
        elseif ("$purge" -match '\((Deleted)?KeyNotFound\)') { Write-Host "purged          key $key" }
        else { $problems.Add("deleted key $key could not be checked: $(("$purge" -split "`n")[0].Trim())") }
    }
}

if ($problems.Count) {
    foreach ($p in $problems) { Write-Host "##vso[task.logissue type=error]$p" }
    exit 1
}
$checked = @()
if ($Mode -ne 'CheckDisposed') { $checked += "$($live.Count) live matter(s), every legal hold as the register says" }
if ($Mode -ne 'CheckHolds') { $checked += "$($disposed.Count) disposed matter(s), each container, scope and key gone" }
Write-Host "Matter documents ($Environment): $($checked -join '; ')."
