# Apply Local Security Policy via secedit INF
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$InfPath,
    [switch]$WhatIf
)

. "$PSScriptRoot\common.ps1"

Ensure-Admin

$working = Join-Path $env:TEMP "AVD-CIS-secpol-$(Get-Date -Format 'yyyyMMddHHmmss')"
New-Item -ItemType Directory -Path $working -Force | Out-Null

$cfg = Join-Path $working 'cfg.inf'
Copy-Item -Path $InfPath -Destination $cfg -Force

$secedb = Join-Path $working 'secedit.sdb'

if ($PSCmdlet.ShouldProcess("$InfPath", 'secedit /configure')) {
    secedit /configure /db $secedb /cfg $cfg /overwrite /quiet
    Write-AVDLog "Applied secedit INF: $InfPath"
}
