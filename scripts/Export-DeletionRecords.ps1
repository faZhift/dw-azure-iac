# The deletion records behind a destruction certificate (REG-DISPOSITION;
# design-stage-07-review-platform.md section 6.4). Exports, from Log
# Analytics, every log record of one matter's disposition run - the
# account lock lifted, the container deleted, its encryption scope
# disabled, its key deleted - as canonical JSON, and prints the SHA-256 of
# the file and of each record for the certificate. Read-only: it only
# queries.
#
#   pwsh -NoProfile -File scripts/Export-DeletionRecords.ps1 -Matter dw-2026-9001 -Environment dev `
#       -From 2026-10-19T00:50:00Z -To 2026-10-19T01:00:00Z -OutFile compliance/evidence/<date>-<matter>-deletion-records.json
#
# Run it within the workspaces' retention (dev 30 days; prod 365): the
# records are gone after that, and only this file and its hash remain.
#
# Sources: the Activity Log (in the platform workspace) for the ARM
# operations; the environment's workspace for the storage service's
# DeleteContainer and the keys vault's KeyDelete. Each record keeps only
# fields that identify the operation and its caller (an identity's object
# ID - never an IP address), so the file can be re-derived and compared:
# the same query over the same window gives each record the same hash
# (the file's own hash also covers its export time).
#
# The Log Analytics query API is called with az rest (no CLI extension).

[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Matter,        # e.g. dw-2026-9001
    [Parameter(Mandatory)] [ValidateSet('dev', 'prod')] [string] $Environment,
    [Parameter(Mandatory)] [datetime] $From,         # UTC window around the disposition run
    [Parameter(Mandatory)] [datetime] $To,
    [Parameter(Mandatory)] [string] $OutFile
)

$ErrorActionPreference = 'Stop'
$account = "stiaclabmatter${Environment}wus"
$container = "matter-$Matter"
$scope = 'matter' + ($Matter -replace '-', '')
$vault = "kv-iaclab-keys-$Environment-wus"
$key = "key-matter-$Matter"
$window = "between (datetime($($From.ToUniversalTime().ToString('o'))) .. datetime($($To.ToUniversalTime().ToString('o'))))"

function Workspace([string] $rg, [string] $name) {
    $id = az monitor log-analytics workspace show -g $rg -n $name --query customerId -o tsv
    if ($LASTEXITCODE -ne 0 -or -not $id) { throw "Workspace $name not found." }
    $id.Trim()
}
function Query([string] $workspace, [string] $kql) {
    $body = Join-Path ([IO.Path]::GetTempPath()) "deletion-query-$([guid]::NewGuid()).json"
    @{ query = $kql } | ConvertTo-Json -Compress | Set-Content -LiteralPath $body -Encoding utf8NoBOM
    try {
        $r = az rest --method post --url "https://api.loganalytics.io/v1/workspaces/$workspace/query" --resource https://api.loganalytics.io --body "@$body" -o json | ConvertFrom-Json -DateKind String
        if ($LASTEXITCODE -ne 0) { throw 'Log Analytics query failed.' }
    } finally { Remove-Item -LiteralPath $body -ErrorAction SilentlyContinue }
    $t = $r.tables[0]
    foreach ($row in $t.rows) {
        $o = [ordered]@{}
        for ($i = 0; $i -lt $t.columns.Count; $i++) { $o[$t.columns[$i].name] = $row[$i] }
        $o
    }
}

$platform = Workspace 'rg-iaclab-platform-wus' 'log-iaclab-platform-wus'
$matterWs = Workspace "rg-iaclab-$Environment-wus" "log-iaclab-$Environment-wus"

# KQL: "contains", not "has" - has matches whole terms only.
$records = @(
    Query $platform "AzureActivity | where TimeGenerated $window | where ActivityStatusValue == 'Success' | where (_ResourceId contains '/storageaccounts/$account/' and (OperationNameValue in~ ('MICROSOFT.AUTHORIZATION/LOCKS/DELETE', 'MICROSOFT.STORAGE/STORAGEACCOUNTS/BLOBSERVICES/CONTAINERS/DELETE') or (OperationNameValue =~ 'MICROSOFT.STORAGE/STORAGEACCOUNTS/ENCRYPTIONSCOPES/WRITE' and _ResourceId endswith '/encryptionscopes/$scope'))) | project source = 'AzureActivity', at = TimeGenerated, operation = OperationNameValue, status = ActivityStatusValue, resource = replace_regex(tolower(_ResourceId), @'^/subscriptions/[^/]+', '(subscription)'), correlationId = CorrelationId, caller = Caller | order by at asc"
    Query $matterWs "StorageBlobLogs | where TimeGenerated $window | where OperationName == 'DeleteContainer' and AccountName == '$account' | project source = 'StorageBlobLogs', at = TimeGenerated, operation = OperationName, status = tostring(StatusCode), resource = tostring(split(Uri, '?')[0]), correlationId = CorrelationId, caller = coalesce(RequesterObjectId, AuthenticationType) | order by at asc"
    Query $matterWs "AzureDiagnostics | where TimeGenerated $window | where ResourceProvider == 'MICROSOFT.KEYVAULT' and Resource =~ '$vault' and OperationName == 'KeyDelete' and id_s contains '/keys/$key' | project source = 'KeyVault AuditEvent', at = TimeGenerated, operation = OperationName, status = tostring(toint(httpStatusCode_d)), resource = tolower(id_s), correlationId = CorrelationId, caller = identity_claim_oid_g | order by at asc"
) | Sort-Object { $_.at }

$need = @('LOCKS/DELETE', 'CONTAINERS/DELETE', 'ENCRYPTIONSCOPES/WRITE', 'DeleteContainer', 'KeyDelete')
$missing = @($need | Where-Object { $n = $_; -not ($records | Where-Object { $_.operation -like "*$n" }) })
if ($missing) { throw "No record of: $($missing -join ', ') in the window - widen it, or the records have aged out of retention." }

$sha = [Security.Cryptography.SHA256]::Create()
function Hash([string] $s) { ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($s))) -replace '-', '').ToLower() }

$doc = [ordered]@{
    matter    = $Matter
    query     = [ordered]@{ from = $From.ToUniversalTime().ToString('o'); to = $To.ToUniversalTime().ToString('o'); exportedAt = (Get-Date).ToUniversalTime().ToString('o') }
    records   = @($records | ForEach-Object { $j = $_ | ConvertTo-Json -Compress; [ordered]@{ sha256 = (Hash $j); record = $_ } })
}
$json = ($doc | ConvertTo-Json -Depth 5) -replace "`r`n", "`n"
[IO.File]::WriteAllText((Resolve-Path -LiteralPath (Split-Path -Parent $OutFile)).Path + [IO.Path]::DirectorySeparatorChar + (Split-Path -Leaf $OutFile), $json + "`n", [Text.UTF8Encoding]::new($false))

"| Time (UTC) | Source | Operation | Status | SHA-256 of the record |"
'|---|---|---|---|---|'
foreach ($r in $doc.records) { "| $($r.record.at) | $($r.record.source) | $($r.record.operation) | $($r.record.status) | ``$($r.sha256)`` |" }
''
"File $OutFile, SHA-256 $((Get-FileHash -Algorithm SHA256 -LiteralPath $OutFile).Hash.ToLower())"
