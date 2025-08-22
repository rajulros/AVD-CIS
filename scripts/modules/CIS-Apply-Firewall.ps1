# Apply Windows Defender Firewall rules from CSV
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [switch]$WhatIf
)

. "$PSScriptRoot\common.ps1"

<#
CSV schema:
Name,Direction,Action,Protocol,LocalPort,RemotePort,Program,Service,Profile,RemoteAddress,Enabled
Allow RDP,Inbound,Allow,TCP,3389,,,%SystemRoot%\System32\svchost.exe,,Domain,Any,True
Block SMB Out,Outbound,Block,TCP,,445,,,,Any,True
#>

Ensure-Admin

$rules = Import-Csv -Path $CsvPath

# Backup current
$backupFolder = New-AVDBackupFolder
Backup-AVDFirewall -BackupFolder $backupFolder

foreach ($r in $rules) {
    $params = @{
        DisplayName = $r.Name
        Direction = $r.Direction
        Action     = $r.Action
        Enabled    = if ($r.Enabled -match '^(1|true)$') {'True'} else {'False'}
        Profile    = (($r.Profile -split ';' | ForEach-Object { $_.Trim() }) -join ',')
    }
    if ($r.Protocol) { $params['Protocol'] = $r.Protocol }
    if ($r.LocalPort) { $params['LocalPort'] = $r.LocalPort }
    if ($r.RemotePort) { $params['RemotePort'] = $r.RemotePort }
    if ($r.Program) { $params['Program'] = $ExecutionContext.SessionState.Path.ExpandEnvironmentVariables($r.Program) }
    if ($r.Service) { $params['Service'] = $r.Service }
    if ($r.RemoteAddress) { $params['RemoteAddress'] = $r.RemoteAddress }

    if ($PSCmdlet.ShouldProcess($r.Name, 'New-NetFirewallRule')) {
        # Remove existing rule with same name to make idempotent
        Get-NetFirewallRule -DisplayName $r.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
        New-NetFirewallRule @params | Out-Null
        Write-AVDLog "Firewall rule applied: $($r.Name)"
    }
}
