# AVD optimization module: scheduled tasks, provisioned apps, registry tweaks, Defender exclusions
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$BaselineRoot,
    [switch]$WhatIf
)

. "$PSScriptRoot\common.ps1"

Ensure-Admin

$avdRoot = if ($BaselineRoot) { $BaselineRoot } else { Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'baselines' }
$avdPath = Join-Path $avdRoot 'avd'

# 1) Registry optimizations
$regCsv = Join-Path $avdPath 'registry.csv'
if (Test-Path $regCsv) {
    . "$PSScriptRoot\CIS-Apply-Registry.ps1" -CsvPath $regCsv -WhatIf:$WhatIf
}

# 2) Disable noisy scheduled tasks
$tasksCsv = Join-Path $avdPath 'scheduledTasks.csv'
if (Test-Path $tasksCsv) {
    $tasks = Import-Csv $tasksCsv
    foreach ($t in $tasks) {
        if ($t.Action -ne 'Disable') { continue }
        $full = "$(if ($t.TaskPath) { $t.TaskPath } else { '\\' })$($t.TaskName)"
        if ($PSCmdlet.ShouldProcess($full, 'Disable-ScheduledTask')) {
            Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction SilentlyContinue | Out-Null
            Write-AVDLog "Disabled scheduled task: $($t.TaskPath)$($t.TaskName)"
        }
    }
}

# 3) Remove non-essential provisioned apps (applies to new users)
$appsCsv = Join-Path $avdPath 'provisionedApps.csv'
if (Test-Path $appsCsv) {
    $apps = Import-Csv $appsCsv
    foreach ($a in $apps) {
        if ($a.Action -ne 'Remove') { continue }
        $pattern = $a.PackagePattern
        $pkgs = Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -like $pattern }
        foreach ($p in $pkgs) {
            if ($PSCmdlet.ShouldProcess($p.DisplayName, 'Remove-AppxProvisionedPackage')) {
                Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName | Out-Null
                Write-AVDLog "Removed provisioned app: $($p.DisplayName)"
            }
        }
    }
}

# 4) Defender exclusions for FSLogix and profile containers (if Defender is enabled)
$defCsv = Join-Path $avdPath 'defenderExclusions.csv'
if (Test-Path $defCsv) {
    $defs = Import-Csv $defCsv
    foreach ($d in $defs) {
        $type = $d.Type; $val = $d.Value
        if ($PSCmdlet.ShouldProcess("$type:$val", 'Add-MpPreference')) {
            switch ($type) {
                'Path' { Add-MpPreference -ExclusionPath $val }
                'Process' { Add-MpPreference -ExclusionProcess $val }
                'Extension' { Add-MpPreference -ExclusionExtension $val }
                default { Write-AVDLog "Unknown Defender exclusion type: $type" -Level WARN }
            }
        }
    }
}

Write-AVDLog 'AVD optimizations applied.'
