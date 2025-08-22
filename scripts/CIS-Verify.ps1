# Verify compliance against baseline inputs
[CmdletBinding()]
param(
    [ValidateSet('Level1','Level2')][string]$Level = 'Level1'
)

. "$PSScriptRoot\modules\common.ps1"

Ensure-Admin

$root = Split-Path -Parent $PSScriptRoot
$baselineRoot = Join-Path $root 'baselines'

$results = @()

# Verify registry
$regCsv = Join-Path $baselineRoot "registry/$Level.csv"
if (Test-Path $regCsv) {
    $items = Import-Csv $regCsv
    foreach ($i in $items) {
        if ($i.Action -ne 'Set') { continue }
        $path = "Registry::$($i.Key)"
        $ok = $false
        if (Test-Path $path) {
            $prop = Get-ItemProperty -Path $path -Name $i.Name -ErrorAction SilentlyContinue
            if ($null -ne $prop) {
                $current = ($prop.$($i.Name)).ToString()
                $ok = ($current -eq $i.Value)
            }
        }
        $results += [pscustomobject]@{ Area='Registry'; Key=$i.Key; Name=$i.Name; Expected=$i.Value; Compliant=$ok }
    }
} else {
    Write-AVDLog "Registry baseline missing: $regCsv" -Level WARN
}

# Verify services
$svcCsv = Join-Path $baselineRoot 'services/services.csv'
if (Test-Path $svcCsv) {
    $items = Import-Csv $svcCsv
    foreach ($i in $items) {
        if ($i.Action -ne 'Set') { continue }
        $svc = Get-Service -Name $i.ServiceName -ErrorAction SilentlyContinue
        if ($null -eq $svc) {
            $results += [pscustomobject]@{ Area='Service'; Key=$i.ServiceName; Name='StartupType'; Expected=$i.StartupType; Compliant=$false }
            continue
        }
    # Get actual startup type via WMI (Get-Service doesn't expose startup type)
    $w = Get-WmiObject -Class Win32_Service -Filter "Name='$($i.ServiceName)'"
    $map = @{ 'Automatic'='Auto'; 'Manual'='Manual'; 'Disabled'='Disabled' }
    $actual = $map[$w.StartMode]
        $results += [pscustomobject]@{ Area='Service'; Key=$i.ServiceName; Name='StartupType'; Expected=$i.StartupType; Compliant=($actual -eq $i.StartupType) }
    }
} else {
    Write-AVDLog 'Services baseline missing: baselines/services/services.csv' -Level WARN
}

# Verify firewall rules exist by name
$fwCsv = Join-Path $baselineRoot 'firewall/rules.csv'
if (Test-Path $fwCsv) {
    $items = Import-Csv $fwCsv
    foreach ($i in $items) {
        $exists = $null -ne (Get-NetFirewallRule -DisplayName $i.Name -ErrorAction SilentlyContinue)
        $results += [pscustomobject]@{ Area='Firewall'; Key=$i.Name; Name='Exists'; Expected='True'; Compliant=$exists }
    }
} else {
    Write-AVDLog 'Firewall baseline missing: baselines/firewall/rules.csv' -Level WARN
}

$results | Sort-Object Area, Key, Name | Format-Table -AutoSize

$nonCompliant = $results | Where-Object { -not $_.Compliant }
if ($nonCompliant) {
    Write-Host "Non-compliant items: $($nonCompliant.Count)" -ForegroundColor Yellow
    $nonCompliant | Export-Csv -Path (Join-Path $AVD_CIS_Logs "noncompliant-$((Get-Date).ToString('yyyyMMdd-HHmmss')).csv") -NoTypeInformation
    exit 2
} else {
    Write-Host 'All checks passed.' -ForegroundColor Green
}
