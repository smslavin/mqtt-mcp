#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Install the MqttMCP server as a Windows service via NSSM.

.DESCRIPTION
    Installs one service: "<ServicePrefix> MqttMCP" (port 8001 by default).
    NSSM must be on PATH (https://nssm.cc/download). Run as Administrator.

    graccess-mcp's install_services.ps1 calls this script for this service,
    with its -MqttMcpPort, -BindHost and -SiteAddress. Re-running this script
    keeps the port the service already has unless -Port is given, so it can't
    move the server off the port the aggregator and the site expect (on
    MDDEMO, 8003; 8001 is IIS there).

.PARAMETER Port
    Port to listen on. Default: the existing service's port, else 8001.

.PARAMETER BindHost
    Address to listen on. Default: the existing service's, else 127.0.0.1
    (this machine only). Give this machine's own address when the site's
    web-app machine connects from elsewhere (mqtt-mcp#9); a wildcard such as
    0.0.0.0 is refused. The server has no auth of its own, so a remote bind
    also needs -SiteAddress, refuses to install unless Windows Firewall is on
    and blocks inbound by default for every network this machine uses, and
    creates a rule that lets only the site's machine in (#12). Give
    127.0.0.1 to move a remote install back to loopback.

.PARAMETER SiteAddress
    With a remote -BindHost: the site machine's IP address (or several,
    comma-separated). The firewall rule this script creates allows only
    these. Names, subnets and wildcards are refused. Default: the addresses
    of the rule an earlier remote install created.

.PARAMETER AcceptOpenFirewall
    With a remote -BindHost: install even though Windows Firewall is off, or
    allows inbound by default, on a network profile in use, with a warning
    instead of stopping. Only for a machine that a network firewall already
    keeps every machine but the site's away from. The rule is still created,
    and takes effect if Windows Firewall is turned on later.

.PARAMETER ServicePrefix
    The service name's prefix. Default: "AVEVA Agent Recon".

.EXAMPLE
    # Edit the Configuration block below, then:
    .\install_service.ps1
    .\install_service.ps1 -Port 8003
    .\install_service.ps1 -BindHost <MES_IP> -SiteAddress <SITE_IP>
#>
param(
    [ValidateRange(0, 65535)][int]$Port = 0,
    [string]$BindHost = "",
    [string[]]$SiteAddress = @(),
    [switch]$AcceptOpenFirewall,
    [string]$ServicePrefix = "AVEVA Agent Recon"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# -- Configuration --------------------------------------------------------------

$Root             = $PSScriptRoot
$MqttBrokerUrl    = "localhost"
$MqttBrokerPort   = "1883"
$MqttTopicRoot    = "#"
# Local broker service to start before MqttMCP. Ignored if the broker is remote
# or the service is not installed.
$BrokerService    = "mosquitto"

# -- End Configuration ----------------------------------------------------------

if (-not (Get-Command nssm -ErrorAction SilentlyContinue)) {
    Write-Error "nssm not found on PATH. Download from https://nssm.cc/download and add to PATH."
}

$LogDir = Join-Path $Root "logs"
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

$svcName = "$ServicePrefix MqttMCP"
$exe     = Join-Path $Root ".venv-mqtt\Scripts\python.exe"

$existing = Get-Service -Name $svcName -ErrorAction SilentlyContinue

# Keep an existing service's port and bind address unless the parameters say
# otherwise (smslavin/mcp-servers#7).
$params = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName\Parameters"
$current = @((Get-ItemProperty -Path $params -Name AppEnvironmentExtra -ErrorAction SilentlyContinue).AppEnvironmentExtra)
if ($Port -eq 0) {
    $Port = 8001
    $line = $current | Where-Object { $_ -match '^FASTMCP_PORT=(\d+)$' } | Select-Object -First 1
    if ($line -and $line -match '^FASTMCP_PORT=(\d+)$') {
        $Port = [int]$Matches[1]
        Write-Host "Keeping the existing service's port, $Port."
    }
}
if (-not $BindHost) {
    $BindHost = "127.0.0.1"
    $line = $current | Where-Object { $_ -match '^MQTT_MCP_BIND_HOST=(.+)$' } | Select-Object -First 1
    if ($line -and $line -match '^MQTT_MCP_BIND_HOST=(.+)$') {
        $BindHost = $Matches[1]
        Write-Host "Keeping the existing service's bind address, $BindHost."
    }
}
if ($BindHost -in @("0.0.0.0", "::", "*")) {
    Write-Error "-BindHost ${BindHost}: give this machine's own address, not a wildcard."
}
$Loopback = $BindHost -in @("127.0.0.1", "localhost", "::1")

function Get-ExistingSiteAddresses([string]$Group) {
    <# The remote addresses of the rule an earlier remote install created. #>
    @(Get-NetFirewallRule -Group $Group -ErrorAction SilentlyContinue | Get-NetFirewallAddressFilter |
        ForEach-Object { $_.RemoteAddress } | Select-Object -Unique)
}

# A remote bind puts a server with no auth on the network: check the firewall
# will limit it before changing anything (#12).
. (Join-Path $PSScriptRoot "scripts\Firewall.ps1")
$FirewallGroup = Get-SiteFirewallGroup $ServicePrefix
if (-not $Loopback) {
    if ($SiteAddress.Count -eq 0) {
        # A re-run keeps the site addresses too, from the rule it created last time.
        $SiteAddress = @(Get-ExistingSiteAddresses $FirewallGroup)
        if ($SiteAddress.Count -gt 0) { Write-Host "Keeping the existing firewall rule's site address(es), $($SiteAddress -join ', ')." }
    }
    $SiteAddresses = @(ConvertTo-SiteAddresses $SiteAddress)
    Assert-FirewallBlocksByDefault -AcceptOpen:$AcceptOpenFirewall
} elseif ($SiteAddress.Count -gt 0 -or $AcceptOpenFirewall) {
    Write-Error "-SiteAddress and -AcceptOpenFirewall only apply with a remote -BindHost (this machine's own address)."
}

# Whether a process is the service's: NSSM runs the venv's python.exe, a
# launcher that starts the base interpreter, so walk up a few parents.
function Test-ServiceProcess([string]$ServiceName, [int]$ProcessId) {
    $svcPid = (Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue).ProcessId
    if (-not $svcPid) { return $false }
    $id = $ProcessId
    for ($i = 0; $i -lt 4 -and $id; $i++) {
        if ($id -eq $svcPid) { return $true }
        $id = (Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue).ParentProcessId
    }
    return $false
}

# Refuse a port another program holds; the server's own listener is fine.
$listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($listener) {
    $owner = Get-Process -Id $listener.OwningProcess -ErrorAction SilentlyContinue
    $ours = Test-ServiceProcess $svcName $listener.OwningProcess
    if (-not $ours) {
        $name = if ($owner) { $owner.ProcessName } else { "PID $($listener.OwningProcess)" }
        Write-Error "Port $Port is in use by $name. Pick another with -Port."
    }
}

Write-Host "Installing $svcName on port $Port ..." -ForegroundColor Cyan
if ($existing) {
    if ($existing.Status -eq "Running") { nssm stop $svcName confirm }
    nssm remove $svcName confirm
}

nssm install $svcName $exe "server.py"
nssm set $svcName AppDirectory $Root
nssm set $svcName Description "MQTT MCP Server - brownfield MQTT data access (port $Port)"

$envBlock = "FASTMCP_PORT=$Port`nMQTT_MCP_BIND_HOST=$BindHost`nMQTT_BROKER_URL=$MqttBrokerUrl`nMQTT_BROKER_PORT=$MqttBrokerPort`nMQTT_TOPIC_ROOT=$MqttTopicRoot"
nssm set $svcName AppEnvironmentExtra $envBlock

nssm set $svcName AppStdout (Join-Path $LogDir "mqtt-mcp-stdout.log")
nssm set $svcName AppStderr (Join-Path $LogDir "mqtt-mcp-stderr.log")
nssm set $svcName AppStdoutCreationDisposition 4
nssm set $svcName AppStderrCreationDisposition 4
nssm set $svcName AppRotateFiles 1
nssm set $svcName AppRotateBytes 10485760
nssm set $svcName AppTimestampLog 1   # NSSM 2.24-101 pre-release: a timestamp on every log line

nssm set $svcName AppExit Default Restart
nssm set $svcName AppRestartDelay 60000
nssm set $svcName Start SERVICE_AUTO_START

# Start the broker first so server.py connects on its first attempt instead of
# waiting out a retry backoff.
$isLocalBroker = $MqttBrokerUrl -in @("localhost", "127.0.0.1", "::1")
if ($isLocalBroker -and (Get-Service -Name $BrokerService -ErrorAction SilentlyContinue)) {
    nssm set $svcName DependOnService $BrokerService
    Write-Host "Dependency set: $svcName -> $BrokerService"
} elseif ($isLocalBroker) {
    Write-Warning "Broker service '$BrokerService' not found - no dependency set. Install Mosquitto (see README) and re-run."
}

nssm start $svcName
Start-Sleep -Milliseconds 500
$status = (Get-Service -Name $svcName).Status
Write-Host "$svcName - $status" -ForegroundColor Green
Write-Host "Logs: $LogDir"
if (-not $Loopback) {
    Write-Host "`nListening on ${BindHost}:$Port, with no auth of its own; only the site's machine is let in:" -ForegroundColor Yellow
    Set-SiteFirewallRules $FirewallGroup ([ordered]@{ $svcName = $Port }) $SiteAddresses
} else {
    Remove-SiteFirewallRules $FirewallGroup   # left by an earlier remote install; nothing listens remotely now
}
