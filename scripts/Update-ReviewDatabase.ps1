<#
.SYNOPSIS
    Stage 07 (design section 9, "Database users for the app"): applies the
    review app's pending SQL migrations to one database.

.DESCRIPTION
    Signs in with Microsoft Entra ID as whoever `az` is signed in as (the
    pipeline identity, a member of the servers' Entra admin group
    grp-iaclab-sql-admins), with full TLS certificate checking - the same
    way as terraform/scripts/test-sql-login.ps1.

    app/review/db/migrations/*.sql run in name order. Each is recorded in
    dbo.schema_migrations with its SHA-256; an applied migration is never
    run again, and one whose file has changed since fails the run:
    migrations are append-only, like the ledger tables they create. "GO"
    lines split a file into batches.

    -AppUsers (production, PR 07-8c2): the review apps' identities as
    "<identity name>=<client ID>". Each becomes a database user created BY
    SID - the client ID, as Azure SQL derives it - so no Microsoft Graph
    lookup is needed (the server can't read the directory). Both regions'
    identities, so a geo-restored copy already holds the DR app's user.
    Rights are per table and nothing more (owner, 2026-10-20): SELECT,
    INSERT, DELETE on dbo.sessions; SELECT, INSERT on every append-only
    ledger table - coding and audit_events, and from PR 07-8d2 the six
    production tables (ledger tables refuse the rest anyway).

.EXAMPLE
    ./scripts/Update-ReviewDatabase.ps1 -Server sql-iaclab-dev-wus.database.windows.net -Database sqldb-iaclab-dev
#>
param(
    [Parameter(Mandatory)][string]$Server,
    [Parameter(Mandatory)][string]$Database,
    [string]$MigrationsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'app/review/db/migrations'),
    # A serverless database (dev) pauses when idle: keep trying this long.
    [int]$ConnectTimeoutMinutes = 10,
    [string[]]$AppUsers = @()
)
$ErrorActionPreference = 'Stop'

function Open-Connection {
    $deadline = (Get-Date).AddMinutes($ConnectTimeoutMinutes)
    $attempt = 0
    while ($true) {
        $attempt++
        try {
            $token = az account get-access-token --resource https://database.windows.net/ --query accessToken -o tsv
            if ($LASTEXITCODE -ne 0 -or -not $token) { throw 'az could not get an access token for Azure SQL' }
            $c = New-Object System.Data.SqlClient.SqlConnection (
                "Server=tcp:$Server,1433;Database=$Database;Encrypt=True;TrustServerCertificate=False;Connection Timeout=60")
            $c.AccessToken = $token
            $c.Open()
            return $c
        } catch {
            if ((Get-Date) -gt $deadline) { throw "Could not open $Database on $Server after $attempt attempts: $($_.Exception.Message)" }
            Write-Host "Attempt $attempt failed: $($_.Exception.Message) - retrying in 30 seconds (a paused database takes a minute to wake)."
            Start-Sleep -Seconds 30
        }
    }
}

function Invoke-Sql([System.Data.SqlClient.SqlConnection]$Connection, [string]$Sql, [hashtable]$Parameters = @{}) {
    $command = $Connection.CreateCommand()
    $command.CommandText = $Sql
    $command.CommandTimeout = 120
    foreach ($name in $Parameters.Keys) { [void]$command.Parameters.AddWithValue("@$name", $Parameters[$name]) }
    $reader = $command.ExecuteReader()
    try {
        $rows = @()
        while ($reader.Read()) {
            $row = @{}
            for ($i = 0; $i -lt $reader.FieldCount; $i++) { $row[$reader.GetName($i)] = $reader.GetValue($i) }
            $rows += $row
        }
        return , $rows
    } finally {
        $reader.Close()
    }
}

$files = @(Get-ChildItem -Path $MigrationsPath -Filter '*.sql' | Sort-Object Name)
if (-not $files) { throw "No migrations in $MigrationsPath" }

$connection = Open-Connection
try {
    $who = (Invoke-Sql $connection 'SELECT SUSER_SNAME() AS login, DB_NAME() AS db, @@SERVERNAME AS server')[0]
    Write-Host "Signed in as $($who.login) to $($who.db) on $($who.server)."

    [void](Invoke-Sql $connection @"
IF OBJECT_ID(N'dbo.schema_migrations', N'U') IS NULL
    CREATE TABLE dbo.schema_migrations (
        name       VARCHAR(200) NOT NULL CONSTRAINT pk_schema_migrations PRIMARY KEY,
        sha256     CHAR(64)     NOT NULL,
        applied_at DATETIME2(3) NOT NULL CONSTRAINT df_schema_migrations_at DEFAULT SYSUTCDATETIME()
    );
"@)
    $applied = @{}
    foreach ($row in (Invoke-Sql $connection 'SELECT name, sha256 FROM dbo.schema_migrations')) { $applied[$row.name] = $row.sha256 }

    $ran = 0
    foreach ($file in $files) {
        $sha = (Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName).Hash.ToLower()
        if ($applied.ContainsKey($file.Name)) {
            if ($applied[$file.Name] -ne $sha) {
                throw "$($file.Name) was applied with SHA-256 $($applied[$file.Name]) but the file is now $sha. Migrations are append-only: add a new file instead of changing an applied one."
            }
            Write-Host "already applied  $($file.Name)"
            continue
        }
        $batches = ([IO.File]::ReadAllText($file.FullName) -split '(?m)^\s*GO\s*$') | Where-Object { $_.Trim() }
        foreach ($batch in $batches) { [void](Invoke-Sql $connection $batch) }
        [void](Invoke-Sql $connection 'INSERT INTO dbo.schema_migrations (name, sha256) VALUES (@name, @sha)' @{ name = $file.Name; sha = $sha })
        Write-Host "applied          $($file.Name) ($($batches.Count) batches, SHA-256 $sha)"
        $ran++
    }

    # Proof the ledger is what the code says: every append-only table
    # exists as a ledger table (001: coding, audit events; 002, PR 07-8d2:
    # productions, their files, approvals, links, revocations, downloads).
    $ledgerTables = @('coding', 'audit_events', 'productions', 'production_files', 'production_approvals', 'production_links', 'link_revocations', 'link_downloads')
    # Invoke-Sql already returns an array (`return , $rows`): wrapping it in
    # @() would nest it, a count of 1 (deploy #20261022.6, PIR-2026-005).
    $ledger = Invoke-Sql $connection "SELECT name, ledger_type_desc FROM sys.tables WHERE name IN ('$($ledgerTables -join "', '")') ORDER BY name"
    foreach ($t in $ledger) { Write-Host "ledger table     dbo.$($t.name): $($t.ledger_type_desc)" }
    if (@($ledger | Where-Object { $_.ledger_type_desc -ne 'APPEND_ONLY_LEDGER_TABLE' }).Count -or $ledger.Count -ne $ledgerTables.Count) {
        throw "These must all be append-only ledger tables: $($ledgerTables -join ', ')."
    }
    Write-Host "$Database`: $ran migration(s) applied, $($files.Count - $ran) already there."

    # ---- The apps' database users, by SID, with per-table grants.
    # Ledger tables refuse UPDATE and DELETE anyway; only sessions (an
    # ordinary table: sign-out and expiry) may be deleted from.
    $grants = [ordered]@{ 'dbo.sessions' = 'SELECT, INSERT, DELETE' }
    foreach ($t in $ledgerTables) { $grants["dbo.$t"] = 'SELECT, INSERT' }
    foreach ($entry in $AppUsers) {
        $name, $clientId = $entry -split '=', 2
        # Both values go into SQL text (CREATE USER takes no parameters):
        # only the expected shapes are accepted.
        if ($name -notmatch '^id-iaclab-review-[a-z]+-[a-z]+$' -or $clientId -notmatch '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') {
            throw "AppUsers entry '$entry' is not '<id-iaclab-review-...>=<client ID>'"
        }
        $sid = (Invoke-Sql $connection "SELECT CONVERT(VARCHAR(100), CAST(CAST(@clientId AS UNIQUEIDENTIFIER) AS VARBINARY(16)), 1) AS sid" @{ clientId = $clientId })[0].sid
        $existing = Invoke-Sql $connection "SELECT CONVERT(VARCHAR(100), sid, 1) AS sid FROM sys.database_principals WHERE name = @name" @{ name = $name }
        if ($existing.Count -eq 0) {
            [void](Invoke-Sql $connection "CREATE USER [$name] WITH SID = $sid, TYPE = E;")
            Write-Host "created user     $name (by SID, client ID $clientId)"
        } elseif ($existing[0].sid -ne $sid) {
            throw "User $name exists with SID $($existing[0].sid), expected $sid (client ID $clientId)"
        } else {
            Write-Host "user exists      $name"
        }
        foreach ($table in $grants.Keys) {
            [void](Invoke-Sql $connection "GRANT $($grants[$table]) ON $table TO [$name];")
        }
        $rights = Invoke-Sql $connection @"
SELECT OBJECT_SCHEMA_NAME(p.major_id) + '.' + OBJECT_NAME(p.major_id) AS obj, p.permission_name AS perm
FROM sys.database_permissions AS p JOIN sys.database_principals AS u ON u.principal_id = p.grantee_principal_id
WHERE u.name = @name AND p.state = 'G' AND p.class = 1 ORDER BY obj, perm
"@ @{ name = $name }
        Write-Host "rights           $name`: $(($rights | ForEach-Object { "$($_.obj) $($_.perm)" }) -join '; ')"
    }
} finally {
    $connection.Close()
}
