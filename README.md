# AVD-CIS Hardening Toolkit (Windows 11 Enterprise multi-session)

This toolkit helps you apply CIS-style hardening to Windows 11 Enterprise multi-session (Azure Virtual Desktop) safely and repeatably, without embedding proprietary CIS content. It provides:

- Orchestrator script to apply settings end-to-end with logging, backups, and WhatIf
- Modular applicators for Registry, Local Security Policy (secedit), Services, and Firewall
- Verification script to check compliance against your baselines
- Baseline placeholders (CSV/INF) you can fill from your licensed CIS Benchmark or use Microsoft Security Baseline exports

Important: This repo does not redistribute CIS Benchmarks. Populate the baseline files with your licensed settings or import Microsoft baselines.

## Structure

- `scripts/Invoke-AVD-CIS.ps1` – main entry point/orchestrator
- `scripts/modules/common.ps1` – shared utilities (logging, backup, helpers)
- `scripts/modules/CIS-Apply-Registry.ps1` – apply registry settings from CSV
- `scripts/modules/CIS-Apply-Secpol.ps1` – apply Local Security Policy via secedit INF
- `scripts/modules/CIS-Apply-Services.ps1` – enforce service startup modes
- `scripts/modules/CIS-Apply-Firewall.ps1` – apply firewall rules
- `scripts/CIS-Verify.ps1` – verify compliance
- `scripts/Test-AVDHealth.ps1` – quick AVD safety checks post-hardening
- `scripts/image/Prepare-Sysprep.ps1` - prepare VM for sysprep
- `scripts/image/Export-OSDiskToVHD.ps1` - export OS disk to VHD
- `baselines/` – placeholder baselines to fill in
- `logs/` – transcript and JSON logs
- `backups/` – automatic backups prior to changes

## Prerequisites

- Run in elevated PowerShell (Run as Administrator)
- PowerShell 5.1+ (Windows PowerShell default is fine)
- If you have Administrative Templates to apply, download LGPO.exe from Microsoft Security Compliance Toolkit and place it in `tools/LGPO` and provide a GPO backup folder
- Azure CLI installed and logged in for image capture steps

## Quick start

1) Fill baselines with your settings (Level1/Level2 as needed). See `baselines/registry/Level1.csv` for column format and examples.

2) Dry-run (no changes):

```powershell
# In an elevated PowerShell
Set-Location "c:\\Users\\raottakk\\Documents\\AVD-CIS\\scripts"
. .\\modules\\common.ps1
.\\Invoke-AVD-CIS.ps1 -Level Level1 -Mode Enforce -WhatIf
```

3) Apply with automatic backups:

```powershell
Set-Location "c:\\Users\\raottakk\\Documents\\AVD-CIS\\scripts"
. .\\modules\\common.ps1
.\\Invoke-AVD-CIS.ps1 -Level Level1 -Mode Enforce -Backup
```

4) Verify:

```powershell
.\\CIS-Verify.ps1 -Level Level1
```

5) AVD health sanity check:

```powershell
.\\Test-AVDHealth.ps1
```

## Capture image to VHD

Once hardening is complete on your golden VM:

1) Sysprep and shutdown the VM (run inside the VM):

```powershell
Set-Location "c:\Users\raottakk\Documents\AVD-CIS\scripts\image"
.\n./Prepare-Sysprep.ps1 -Mode VM
```

This runs: sysprep /oobe /generalize /shutdown /mode:vm. Ensure all user sessions are logged off and reboot pending is cleared.

2) From your admin workstation (or CloudShell), export the generalized OS disk to a storage account VHD:

```powershell
Set-Location "c:\Users\raottakk\Documents\AVD-CIS\scripts\image"
.
./Export-OSDiskToVHD.ps1 `
  -SubscriptionId <SUB_ID> `
  -ResourceGroup <RG> `
  -VmName <VM_NAME> `
  -StorageAccountName <STORAGE_ACCOUNT> `
  -ContainerName <CONTAINER> `
  -VhdName <desired-name>.vhd `
  -Wait
```

- Requires Azure CLI login and permissions. Uses server-side blob copy from a temporary disk SAS. Revokes access at the end.
- The destination principal must have Storage Blob Data Contributor on the storage account.

3) Use the VHD to create a managed image or to build a new AVD host via your deployment tooling.

### Notes
- If you plan to create a managed image from the VM instead of a VHD, you can use `az image create` after generalizing.
- For AVD, it’s typical to let provisioning install the AVD agents on new hosts; avoid baking agents into the image.

## Baseline inputs

- Registry: `baselines/registry/Level1.csv` or `Level2.csv`
- Services: `baselines/services/services.csv`
- Firewall: `baselines/firewall/rules.csv`
- Secedit (account policies, user rights): `baselines/secedit/Level1.inf` or `Level2.inf`

You can also import Microsoft Security Baseline GPOs with LGPO.exe using the `-LgpoBackupPath` parameter.

## AVD multi-session safety notes

This toolkit preserves critical AVD functionality by:

- Skipping changes to services essential to RDP/AVD (TermService, RmSvc, RDAgent, etc.) unless explicitly whitelisted
- Ensuring Remote Desktop is enabled and listening
- Preserving firewall rules for RDP (TCP 3389) and AVD agent outbound endpoints when specified
- Offering a WhatIf mode and automatic backups for rollback

## AVD optimization (optional)

You can apply Azure Virtual Desktop optimizations during enforcement by passing `-OptimizeAVD`.

- Baselines:
  - `baselines/avd/registry.csv` – common UX/telemetry reductions for multi-session
  - `baselines/avd/scheduledTasks.csv` – disable noisy scheduled tasks
  - `baselines/avd/provisionedApps.csv` – remove non-essential provisioned apps
  - `baselines/avd/defenderExclusions.csv` – Defender exclusions for FSLogix/profile containers

- Run:
```powershell
Set-Location "c:\Users\raottakk\Documents\AVD-CIS\scripts"
. .\modules\common.ps1
.\Invoke-AVD-CIS.ps1 -Level Level1 -Mode Enforce -OptimizeAVD -Backup
```

- Adjust FSLogix paths and your profile share in `defenderExclusions.csv`. Add any app patterns you want to remove from `provisionedApps.csv`.

## Rollback

- Registry: `.reg` exports per hive in `backups/timestamp`
- Local Security Policy: exported INF and SDB
- Firewall: `netsh advfirewall export` backup
- Services: a JSON snapshot of previous startup types

To restore, re-import from the backups or reverse with your configuration management.

## Disclaimer

Use at your own risk. Test in a non-production AVD host pool first. CIS settings can impact user experience and application compatibility.
