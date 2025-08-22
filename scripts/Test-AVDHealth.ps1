# Quick checks to ensure AVD host remains functional after hardening
[CmdletBinding()]
param()

. "$PSScriptRoot\modules\common.ps1"

Ensure-Admin

$checks = @()

# RDP enabled and listening
$rdpEnabled = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name 'fDenyTSConnections').fDenyTSConnections -eq 0
$checks += [pscustomobject]@{ Item='RDP Enabled'; Ok=$rdpEnabled }

$rdpRule = Get-NetFirewallRule -DisplayGroup 'Remote Desktop' -ErrorAction SilentlyContinue | Where-Object { $_.Enabled -eq 'True' -and $_.Direction -eq 'Inbound' }
$checks += [pscustomobject]@{ Item='Firewall RDP Inbound'; Ok=([bool]$rdpRule) }

# AVD Agent services
$svcOk = @('RDAgent','RdAgent','UmRdpService','TermService','SessionEnv') | ForEach-Object { (Get-Service $_ -ErrorAction SilentlyContinue) -ne $null } | Where-Object { $_ -eq $true }
$checks += [pscustomobject]@{ Item='AVD Core Services Present'; Ok=($svcOk.Count -ge 3) }

# Time sync
$checks += [pscustomobject]@{ Item='W32Time Running'; Ok=((Get-Service W32Time -ErrorAction SilentlyContinue).Status -eq 'Running') }

$checks | Format-Table -AutoSize

if (($checks | Where-Object { -not $_.Ok }).Count -gt 0) {
    Write-Warning 'One or more AVD health checks failed.'
    exit 3
} else {
    Write-Host 'AVD health OK.' -ForegroundColor Green
}
