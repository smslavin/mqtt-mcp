#Requires -RunAsAdministrator
param([string]$ServicePrefix = $(if ($env:AGENT_RECON_SERVICE_PREFIX) { $env:AGENT_RECON_SERVICE_PREFIX } else { "AVEVA Agent Recon" }))
$name = "$ServicePrefix MqttMCP"   # one argument: unquoted, nssm got "AVEVA" and removed nothing

# The firewall rule a remote install created (#12), even if the service is already gone.
. (Join-Path $PSScriptRoot "scripts\Firewall.ps1")
Remove-SiteFirewallRules (Get-SiteFirewallGroup $ServicePrefix)

$svc = Get-Service -Name $name -ErrorAction SilentlyContinue
if (-not $svc) { Write-Host "$name not installed."; exit 0 }
if ($svc.Status -eq "Running") { nssm stop $name confirm }
nssm remove $name confirm
if ($LASTEXITCODE -ne 0 -or (Get-Service -Name $name -ErrorAction SilentlyContinue)) {
    Write-Error "$name was not removed (nssm exit code $LASTEXITCODE). A service that depends on it, such as the aggregator, may need stopping first."
    exit 1
}
Write-Host "$name removed."
