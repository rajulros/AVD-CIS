# Enforce Windows Service startup modes from CSV
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [switch]$WhatIf
)

. "$PSScriptRoot\common.ps1"

<#
CSV schema:
ServiceName,StartupType,Action
TermService,Auto,Set
Spooler,Disabled,Set
ServiceName in Get-Service
StartupType in {Auto,Manual,Disabled}
Action in {Set,Skip}
#>

$AVDServiceAllowList = @(
    'TermService','UmRdpService','RdpSaService','RemoteRegistry','Winmgmt','LanmanWorkstation','LanmanServer','SessionEnv','Tiledatamodelsvc','Browser','RDAgent','RdAgent','RemoteDesktopServices','RasMan','NlaSvc','Dnscache','Dhcp','EventLog','WinDefend','W32Time','wscsvc','WdNisSvc','BrokerInfrastructure','ClipSVC','Netlogon','ProfSvc','iphlpsvc'
)

Ensure-Admin

$items = Import-Csv -Path $CsvPath

# Backup before changes
$backupFolder = New-AVDBackupFolder
$svcSnapshotPath = Join-Path $backupFolder 'services-before.json'
Get-Service | Select-Object Name, Status | ConvertTo-Json | Set-Content -Path $svcSnapshotPath

foreach ($i in $items) {
    if ($i.Action -ne 'Set') { continue }
    $name = $i.ServiceName
    $type = $i.StartupType
    if ($AVDServiceAllowList -notcontains $name) {
        Write-AVDLog "Skipping non-allowlisted service: $name" -Level WARN
        continue
    }
    $scType = switch ($type) { 'Auto' { 'auto' } 'Manual' { 'demand' } 'Disabled' { 'disabled' } default { 'demand' } }
    if ($PSCmdlet.ShouldProcess($name, "sc config start= $scType")) {
        sc.exe config $name start= $scType | Out-Null
        Write-AVDLog "Service $name set to $type"
    }
}
