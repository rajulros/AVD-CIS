# Orchestrator for AVD CIS-style hardening
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Level1','Level2')][string]$Level = 'Level1',
    [ValidateSet('Enforce','Verify')][string]$Mode = 'Enforce',
    [string]$LgpoBackupPath,
    [switch]$OptimizeAVD,
    [switch]$Backup,
    [switch]$WhatIf
)

$PSDefaultParameterValues['*:Verbose'] = $true

. "$PSScriptRoot\modules\common.ps1"

Ensure-Admin
Start-AVDTranscript
try {
    Write-AVDLog "Starting AVD CIS orchestration: Level=$Level Mode=$Mode"

    $root = Split-Path -Parent $PSScriptRoot
    $baselineRoot = Join-Path $root 'baselines'

    if ($Backup) {
        $backupFolder = New-AVDBackupFolder
        Export-AVDRegistryBackup -BackupFolder $backupFolder
        Backup-AVDFirewall -BackupFolder $backupFolder
    }

    if ($Mode -eq 'Enforce') {
        # 1) Local Security Policy
        $inf = Join-Path $baselineRoot "secedit/$Level.inf"
        if (Test-Path $inf) {
            . "$PSScriptRoot/modules/CIS-Apply-Secpol.ps1" -InfPath $inf -WhatIf:$WhatIf
        } else {
            Write-AVDLog "No secedit INF found for $Level at $inf" -Level WARN
        }

        # 2) Registry
        $regCsv = Join-Path $baselineRoot "registry/$Level.csv"
        if (Test-Path $regCsv) {
            . "$PSScriptRoot/modules/CIS-Apply-Registry.ps1" -CsvPath $regCsv -WhatIf:$WhatIf
        } else {
            Write-AVDLog "No registry CSV found for $Level at $regCsv" -Level WARN
        }

        # 3) Services
        $svcCsv = Join-Path $baselineRoot 'services/services.csv'
        if (Test-Path $svcCsv) {
            . "$PSScriptRoot/modules/CIS-Apply-Services.ps1" -CsvPath $svcCsv -WhatIf:$WhatIf
        } else {
            Write-AVDLog 'No services CSV found at baselines/services/services.csv' -Level WARN
        }

        # 4) Firewall
        $fwCsv = Join-Path $baselineRoot 'firewall/rules.csv'
        if (Test-Path $fwCsv) {
            . "$PSScriptRoot/modules/CIS-Apply-Firewall.ps1" -CsvPath $fwCsv -WhatIf:$WhatIf
        } else {
            Write-AVDLog 'No firewall CSV found at baselines/firewall/rules.csv' -Level WARN
        }

        # 5) LGPO (optional)
        if ($LgpoBackupPath -and (Test-Path $LgpoBackupPath)) {
            $lgpoExe = Join-Path (Join-Path $root 'tools') 'LGPO\LGPO.exe'
            if (Test-Path $lgpoExe) {
                & $lgpoExe /g $LgpoBackupPath | Out-Null
                Write-AVDLog "LGPO imported from $LgpoBackupPath"
            } else {
                Write-AVDLog 'LGPO.exe not found in tools/LGPO. Skipping LGPO import.' -Level WARN
            }
        }

        # 6) AVD optimization (optional)
        if ($OptimizeAVD) {
            . "$PSScriptRoot/modules/AVD-Optimize.ps1" -WhatIf:$WhatIf
        }
    }

    if ($Mode -eq 'Verify') {
        & "$PSScriptRoot\CIS-Verify.ps1" -Level $Level
    }

    Write-AVDLog 'Completed AVD CIS orchestration.'
}
finally {
    Stop-AVDTranscript
}
