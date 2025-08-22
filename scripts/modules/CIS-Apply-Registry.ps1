# Apply registry settings from CSV baseline
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [switch]$WhatIf
)

. "$PSScriptRoot\common.ps1"

<#
CSV schema:
Hive,Key,Name,Type,Value,Action
HKLM,HKEY_LOCAL_MACHINE\Software\Policies\...,SomeValue,REG_DWORD,1,Set
HKLM,HKEY_LOCAL_MACHINE\Software\Policies\...,SomeValue,, ,Delete
Type in {REG_SZ, REG_DWORD, REG_QWORD, REG_BINARY, REG_MULTI_SZ, REG_EXPAND_SZ}
Action in {Set,Delete}
#>

function Set-RegistryValue {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Hive,
        [string]$Key,
        [string]$Name,
        [string]$Type,
        [string]$Value
    )
    # Normalize common short hives to full for Registry:: provider
    $normalized = $Key -replace '^HKLM\\','HKEY_LOCAL_MACHINE\\' -replace '^HKCU\\','HKEY_CURRENT_USER\\'
    $path = "Registry::$normalized"
    if ($PSCmdlet.ShouldProcess("$Key\\$Name", 'Set')) {
        if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
        if ($Type -eq 'REG_DWORD') {
            New-ItemProperty -Path $path -Name $Name -PropertyType DWord -Value ([int64]$Value) -Force | Out-Null
        } elseif ($Type -eq 'REG_QWORD') {
            New-ItemProperty -Path $path -Name $Name -PropertyType QWord -Value ([int64]$Value) -Force | Out-Null
        } elseif ($Type -eq 'REG_MULTI_SZ') {
            New-ItemProperty -Path $path -Name $Name -PropertyType MultiString -Value ($Value -split ';') -Force | Out-Null
        } elseif ($Type -eq 'REG_BINARY') {
            $bytes = ($Value -split ' ') | ForEach-Object { [byte]('0x' + $_) }
            New-ItemProperty -Path $path -Name $Name -PropertyType Binary -Value $bytes -Force | Out-Null
        } elseif ($Type -eq 'REG_EXPAND_SZ') {
            New-ItemProperty -Path $path -Name $Name -PropertyType ExpandString -Value $Value -Force | Out-Null
        } else {
            New-ItemProperty -Path $path -Name $Name -PropertyType String -Value $Value -Force | Out-Null
        }
    }
}

function Remove-RegistryValue {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Key,[string]$Name)
    $normalized = $Key -replace '^HKLM\\','HKEY_LOCAL_MACHINE\\' -replace '^HKCU\\','HKEY_CURRENT_USER\\'
    $path = "Registry::$normalized"
    if (Test-Path $path) {
        if ($PSCmdlet.ShouldProcess("$Key\\$Name", 'Remove')) {
            Remove-ItemProperty -Path $path -Name $Name -Force -ErrorAction SilentlyContinue
        }
    }
}

Ensure-Admin

$items = Import-Csv -Path $CsvPath
foreach ($i in $items) {
    $action = $i.Action.Trim()
    if ($action -eq 'Set') {
        Write-AVDLog "Set: $($i.Key) [$($i.Type)] $($i.Name) = $($i.Value)"
        Set-RegistryValue -Hive $i.Hive -Key $i.Key -Name $i.Name -Type $i.Type -Value $i.Value -WhatIf:$WhatIf
    } elseif ($action -eq 'Delete') {
        Write-AVDLog "Delete: $($i.Key) $($i.Name)"
        Remove-RegistryValue -Key $i.Key -Name $i.Name -WhatIf:$WhatIf
    } else {
        Write-AVDLog "Unknown action: $action for $($i.Key) $($i.Name)" -Level WARN
    }
}
