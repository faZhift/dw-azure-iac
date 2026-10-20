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

    The app's database users (by SID, both regions' identities) join this
    step with production's app (PR 07-8c2).

.EXAMPLE
    ./scripts/Update-ReviewDatabase.ps1 -Server sql-iaclab-dev-wus.database.windows.net -Database sqldb-iaclab-dev
#>
param(
    [Parameter(Mandatory)][string]$Server,
    [Parameter(Mandatory)][string]$Database,
    [string]$MigrationsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'app/review/db/migrations'),
    # A serverless database (dev) pauses when idle: keep trying this long.
    [int]$ConnectTimeoutMinutes = 10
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

    # Proof the ledger is what the code says: both append-only tables exist
    # as ledger tables.
    $ledger = Invoke-Sql $connection "SELECT name, ledger_type_desc FROM sys.tables WHERE name IN ('coding', 'audit_events') ORDER BY name"
    foreach ($t in $ledger) { Write-Host "ledger table     dbo.$($t.name): $($t.ledger_type_desc)" }
    if (@($ledger | Where-Object { $_.ledger_type_desc -ne 'APPEND_ONLY_LEDGER_TABLE' }).Count -or $ledger.Count -ne 2) {
        throw 'dbo.coding and dbo.audit_events must both be append-only ledger tables.'
    }
    Write-Host "$Database`: $ran migration(s) applied, $($files.Count - $ran) already there."
} finally {
    $connection.Close()
}
