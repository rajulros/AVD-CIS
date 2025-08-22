# Common utilities for AVD-CIS toolkit
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Globals
# This module lives at <repo>\scripts\modules\common.ps1. Repo root is two levels up.
$Global:AVD_CIS_Root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSCommandPath))
$Global:AVD_CIS_Logs = Join-Path $AVD_CIS_Root 'logs'
$Global:AVD_CIS_Backups = Join-Path $AVD_CIS_Root 'backups'

if (-not (Test-Path $AVD_CIS_Logs)) { New-Item -ItemType Directory -Path $AVD_CIS_Logs | Out-Null }
if (-not (Test-Path $AVD_CIS_Backups)) { New-Item -ItemType Directory -Path $AVD_CIS_Backups | Out-Null }

function Start-AVDTranscript {
    $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
    $logPath = Join-Path $AVD_CIS_Logs "transcript-$ts.txt"
    Start-Transcript -Path $logPath -Force | Out-Null
    Write-Verbose "Transcript started: $logPath"
}

function Stop-AVDTranscript {
    if ($Host -and $Host.UI) {
        Stop-Transcript | Out-Null
    }
}

function Write-AVDLog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','WARN','ERROR','DEBUG')][string]$Level = 'INFO'
    )
    $ts = Get-Date -Format o
    $entry = [pscustomobject]@{ time=$ts; level=$Level; msg=$Message }
    $json = $entry | ConvertTo-Json -Compress
    Add-Content -Path (Join-Path $AVD_CIS_Logs 'events.jsonl') -Value $json
    switch ($Level) {
        'INFO' { Write-Host $Message -ForegroundColor Cyan }
        'WARN' { Write-Warning $Message }
        'ERROR' { Write-Error $Message }
        'DEBUG' { Write-Verbose $Message }
    }
}

function New-AVDBackupFolder {
    $folder = Join-Path $AVD_CIS_Backups (Get-Date -Format 'yyyyMMdd-HHmmss')
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    return $folder
}

function Export-AVDRegistryBackup {
    param([Parameter(Mandatory)][string]$BackupFolder)
    Write-AVDLog "Exporting registry backup to $BackupFolder"
    $pairs = @{
        'HKLM' = 'HKLM\SYSTEM';
        'HKCU' = 'HKCU';
    }
    foreach ($k in $pairs.Keys) {
        $out = Join-Path $BackupFolder "$k.reg"
        & reg.exe export $k $out /y | Out-Null
    }
}

function Backup-AVDFirewall {
    param([Parameter(Mandatory)][string]$BackupFolder)
    $out = Join-Path $BackupFolder 'firewall.wfw'
    netsh advfirewall export $out | Out-Null
    Write-AVDLog "Firewall exported to $out"
}

function Get-IsAdmin {
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object System.Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Ensure-Admin {
    if (-not (Get-IsAdmin)) {
        throw 'This script must be run as Administrator.'
    }
}

Export-ModuleMember -Function *-AVD*
