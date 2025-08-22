# Prepare and run Sysprep on Windows 11 Enterprise multi-session for AVD imaging
[CmdletBinding()]
param(
    [switch]$NoRearm,
    [ValidateSet('VM','System')][string]$Mode = 'VM',
    [switch]$SkipCleanup
)

# Notes:
# - For Azure images, recommended sysprep: /oobe /generalize /shutdown /mode:vm
# - Ensure all user sessions are logged off; run elevated.
# - Consider uninstalling AVD Agent from the image and let provisioning install it.

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run this script as Administrator.'
    }
}

Test-IsAdmin

Write-Host 'Validating pending reboot and setup state...'
# If there is a pending reboot, advise but continue only if user insists (no prompt here; log only).
$pending = 0
try {
    $wu = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' -ErrorAction SilentlyContinue
    if ($wu) { $pending++ }
} catch {}
try {
    $cbs = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending' -ErrorAction SilentlyContinue
    if ($cbs) { $pending++ }
} catch {}
if ($pending -gt 0) {
    Write-Warning 'A reboot is pending. It is recommended to reboot before Sysprep.'
}

if (-not $SkipCleanup) {
    Write-Host 'Performing light cleanup (temp files, delivery optimization cache, event logs)...'
    try { wevtutil el | ForEach-Object { wevtutil cl $_ } } catch {}
    try { Get-ChildItem $env:TEMP -Recurse -ErrorAction SilentlyContinue | Remove-Item -Force -Recurse -ErrorAction SilentlyContinue } catch {}
    try { Dism.exe /Online /Cleanup-Image /StartComponentCleanup | Out-Null } catch {}
    try { Remove-Item -Path 'C:\Windows\SoftwareDistribution\Download\*' -Force -Recurse -ErrorAction SilentlyContinue } catch {}
}

# Ensure RDP shadow or sessions are closed (advisory)
$query = (quser 2>$null)
if ($LASTEXITCODE -eq 0 -and ($query | Select-String 'Active')) {
    Write-Warning 'Active user sessions detected. Sysprep may fail. Ensure all sessions are logged off.'
}

# Compose Sysprep arguments
$sysprep = Join-Path $env:WINDIR 'System32\Sysprep\sysprep.exe'
if (-not (Test-Path $sysprep)) { throw "Sysprep not found at $sysprep" }

$modeArg = if ($Mode -eq 'VM') { '/mode:vm' } else { '' }
# NoRearm switch is intentionally not used by default; for special cases only.

$arguments = @('/oobe','/generalize','/shutdown', $modeArg) | Where-Object { $_ -and $_.Trim() -ne '' }

Write-Host "Running Sysprep: $sysprep $($arguments -join ' ')" -ForegroundColor Cyan
& $sysprep @arguments
