<#
.SYNOPSIS
  Mirrors E:\Commercial\Gari App to E:\Commercial\Gari App Drive Backup
  for clean Google Drive for Desktop syncing (skipping heavy build caches).
#>
$Source = "E:\Commercial\Gari App"
$Destination = "E:\Commercial\Gari App Drive Backup"

if (-not (Test-Path $Destination)) {
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
}

Write-Host "Syncing '$Source' -> '$Destination'..." -ForegroundColor Cyan

robocopy $Source $Destination /MIR /Z /R:2 /W:2 /MT:8 /NFL /NDL /NP `
    /XD "build" ".dart_tool" ".gradle" ".kotlin" "ephemeral" ".symlinks" "DerivedData" ".idea" ".tmp.driveupload"

# Robocopy exit codes 0-7 indicate success (with/without copied/extra files)
if ($LASTEXITCODE -lt 8) {
    Write-Host "Sync completed successfully (exit code $LASTEXITCODE)." -ForegroundColor Green
    exit 0
} else {
    Write-Error "Robocopy failed with exit code $LASTEXITCODE."
    exit $LASTEXITCODE
}
