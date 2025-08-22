# Export generalized VM OS disk to a VHD in Azure Storage using Azure CLI
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SubscriptionId,
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$VmName,
    [Parameter(Mandatory)][string]$StorageAccountName,
    [Parameter(Mandatory)][string]$ContainerName,
    [Parameter(Mandatory)][string]$VhdName,
    [int]$SasDurationSeconds = 3600,
    [switch]$GeneralizeVm,
    [switch]$SkipDeallocate,
    [switch]$Wait
)

# Requirements:
# - Azure CLI installed and logged in: az login
# - Permissions: Reader on VM + Read on Disk, and Storage Blob Data Contributor on destination storage
# - Destination container must exist

function Require-AzCli {
    $az = Get-Command az -ErrorAction SilentlyContinue
    if (-not $az) { throw 'Azure CLI (az) is required. Install from https://aka.ms/azure-cli' }
}

function Az([string]$cmd) {
    Write-Host "az $cmd" -ForegroundColor DarkGray
    $out = az $cmd 2>&1
    if ($LASTEXITCODE -ne 0) { throw $out }
    return $out
}

Require-AzCli

# Set subscription
Az "account set --subscription $SubscriptionId" | Out-Null

# Ensure destination container exists
try {
    az storage container show --account-name $StorageAccountName --name $ContainerName --auth-mode login --only-show-errors 1>$null 2>$null
    if ($LASTEXITCODE -ne 0) {
        az storage container create --account-name $StorageAccountName --name $ContainerName --auth-mode login 1>$null
    }
} catch {}

# Optionally deallocate VM (recommended before generalize/export)
if (-not $SkipDeallocate) {
    Az "vm deallocate --resource-group $ResourceGroup --name $VmName" | Out-Null
}

# Optionally mark VM generalized (metadata) – not required for blob export, but useful if creating an image later
if ($GeneralizeVm) {
    Az "vm generalize --resource-group $ResourceGroup --name $VmName" | Out-Null
}

# Get Disk name and id
$diskName = (Az "vm show --resource-group $ResourceGroup --name $VmName --query storageProfile.osDisk.name -o tsv").Trim()
$diskId = (Az "vm show --resource-group $ResourceGroup --name $VmName --query storageProfile.osDisk.id -o tsv").Trim()
if (-not $diskName) { throw 'Failed to resolve OS disk name.' }

# Grant read SAS on the disk
$grant = Az "disk grant-access --duration-in-seconds $SasDurationSeconds --access-level Read --name $diskName --resource-group $ResourceGroup"
$diskSas = ($grant | ConvertFrom-Json).accessSas
if (-not $diskSas) { throw 'Failed to obtain disk SAS URL.' }

# Start server-side copy to blob
$destBlob = "$VhdName"; if (-not $destBlob.ToLower().EndsWith('.vhd')) { $destBlob += '.vhd' }
Az "storage blob copy start --source-uri `"$diskSas`" --destination-container $ContainerName --destination-blob `"$destBlob`" --account-name $StorageAccountName --auth-mode login" | Out-Null

Write-Host "Copy started: https://$StorageAccountName.blob.core.windows.net/$ContainerName/$destBlob" -ForegroundColor Green

# Optionally wait for completion and revoke access
if ($Wait) {
    while ($true) {
        Start-Sleep -Seconds 15
        $status = Az "storage blob show --container-name $ContainerName --name `"$destBlob`" --account-name $StorageAccountName --auth-mode login --query properties.copy.status -o tsv"
        Write-Host "Copy status: $status"
        if ($status -eq 'success') { break }
        if ($status -eq 'failed' -or $status -eq 'aborted') { throw "Blob copy $status" }
    }
}

# Revoke SAS on disk (safe even if copy ongoing, as copy is server-side)
Az "disk revoke-access --name $diskName --resource-group $ResourceGroup" | Out-Null
Write-Host 'Disk SAS access revoked.' -ForegroundColor Cyan
