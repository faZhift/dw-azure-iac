# Prints this machine's public IPv4 address as JSON for Terraform's
# `external` data source: {"ip":"x.x.x.x","source":"<where it came from>"}.
# Used for the SQL firewall rule allow-admin-pc (see ../main.tf).
#
# Asks three independent services in turn, so no single outside website
# can block a plan - including a Disaster Recovery plan:
#   1. api.ipify.org          (ipify)
#   2. checkip.amazonaws.com  (Amazon Web Services)
#   3. icanhazip.com          (Cloudflare)
# If all three fail, it falls back to the LAST KNOWN GOOD address, which
# every successful lookup saves to %LOCALAPPDATA%\iaclab\last-admin-ip.txt
# on this machine. Only if there's no saved address either does it fail.
#
# Windows PowerShell 5.1 or later (the pipeline agent and your PC are both
# Windows). Terraform sends a JSON query on stdin; this script needs none.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$services = @(
    'https://api.ipify.org',
    'https://checkip.amazonaws.com',
    'https://icanhazip.com'
)
$cacheDir  = Join-Path $env:LOCALAPPDATA 'iaclab'
$cacheFile = Join-Path $cacheDir 'last-admin-ip.txt'
$ipv4      = '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$'

function Test-IPv4([string]$value) {
    if ($value -notmatch $ipv4) { return $false }
    foreach ($octet in $Matches[1..4]) { if ([int]$octet -gt 255) { return $false } }
    return $true
}

function Write-Result([string]$ip, [string]$source) {
    # The external data source requires a flat JSON object of strings.
    [Console]::Out.Write((@{ ip = $ip; source = $source } | ConvertTo-Json -Compress))
    exit 0
}

foreach ($url in $services) {
    try {
        $ip = ([string](Invoke-RestMethod -Uri $url -TimeoutSec 10 -UseBasicParsing)).Trim()
        if (Test-IPv4 $ip) {
            New-Item -ItemType Directory -Force -Path $cacheDir | Out-Null
            Set-Content -Path $cacheFile -Value $ip -NoNewline -Encoding ASCII
            Write-Result $ip $url
        }
    } catch {
        # Unreachable, timed out, or not an IPv4 answer - try the next one.
    }
}

if (Test-Path $cacheFile) {
    $ip = (Get-Content -Path $cacheFile -Raw).Trim()
    if (Test-IPv4 $ip) {
        Write-Result $ip "last known good ($cacheFile)"
    }
}

[Console]::Error.WriteLine("No public IP: all three lookup services failed and there is no saved address in $cacheFile.")
exit 1
