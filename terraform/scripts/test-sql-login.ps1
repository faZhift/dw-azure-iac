# Proves a database is actually usable, not just that Terraform created it:
# signs in with Microsoft Entra ID (the identity `az` is signed in as),
# with full TLS (Transport Layer Security) certificate checking, runs one
# read-only query, and checks which server answered.
#
# Used by the pipeline after Disaster Recovery applies (see
# docs/03-dr-runbook.md), e.g.:
#   test-sql-login.ps1 -Address sqlalias-iaclab-drill.database.windows.net `
#                      -Database sqldb-iaclab-prod -ExpectedServer sql-iaclab-prod-cnc
#
# Retries for up to -TimeoutMinutes: a DNS alias takes up to 2 minutes to
# update, and a just-restored database can take a moment to accept logins.
# PowerShell 7 on Windows or Linux (System.Data.SqlClient ships with it;
# the pipeline runs it with pwsh since stage 08d).

param(
    [Parameter(Mandatory)] [string] $Address,        # server name or alias, *.database.windows.net
    [Parameter(Mandatory)] [string] $Database,
    [Parameter(Mandatory)] [string] $ExpectedServer, # what @@SERVERNAME must say
    [int] $TimeoutMinutes = 10
)

$ErrorActionPreference = 'Stop'
$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$attempt = 0

while ($true) {
    $attempt++
    try {
        $token = az account get-access-token --resource https://database.windows.net/ --query accessToken -o tsv
        if ($LASTEXITCODE -ne 0 -or -not $token) { throw "az could not get an access token for Azure SQL" }

        $connection = New-Object System.Data.SqlClient.SqlConnection (
            "Server=tcp:$Address,1433;Database=$Database;Encrypt=True;TrustServerCertificate=False;Connection Timeout=60")
        $connection.AccessToken = $token
        try {
            $connection.Open()
            $command = $connection.CreateCommand()
            $command.CommandText = 'SELECT @@SERVERNAME, DB_NAME(), SUSER_SNAME()'
            $reader = $command.ExecuteReader()
            [void]$reader.Read()
            $server, $db, $login = $reader[0], $reader[1], $reader[2]
        } finally {
            $connection.Close()
        }

        if ($server -ne $ExpectedServer) {
            throw "answered by $server, expected $ExpectedServer - the address points at the wrong server (or the DNS change hasn't arrived yet)"
        }
        Write-Host "OK: signed in through $Address as $login; server=$server database=$db (attempt $attempt)."
        exit 0
    } catch {
        $message = $_.Exception.Message
        if ((Get-Date) -gt $deadline) {
            Write-Host "##vso[task.logissue type=error]Could not use $Database through $Address after $attempt attempts: $message"
            exit 1
        }
        Write-Host "Attempt $attempt failed: $message - retrying in 30 seconds."
        Start-Sleep -Seconds 30
    }
}
