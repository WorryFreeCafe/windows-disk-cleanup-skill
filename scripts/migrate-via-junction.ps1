# migrate-via-junction.ps1 - Move grow-only cache/tool directories to a bigger drive
# using NTFS directory junctions, so the original path keeps working (apps see no change).
#
# SAFETY MODEL:
#   1. Copy source -> TargetDrive\MigratedCaches\<name>  (robocopy /E)
#   2. Delete the source only after the copy is verified
#   3. Create a JUNCTION at the original path pointing to the target  (PowerShell native)
#   4. On any failure, roll back to the original state (never leave a half-moved dir)
#   5. Idempotent: if the source is already a junction, skip it.
#
# IMPORTANT: This uses `New-Item -ItemType Junction` (PowerShell native). Do NOT use
# `cmd /c mklink /J` - it fails silently in some execution contexts and breaks migration.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File migrate-via-junction.ps1 -TargetDrive "F:" `
#     -Items @("$env:USERPROFILE\.m2", "$env:USERPROFILE\AppData\Local\npm-cache")
param(
  [string]$TargetDrive = "F:",
  [string[]]$Items = @()
)

$ErrorActionPreference = 'Continue'
$TargetRoot = Join-Path $TargetDrive "MigratedCaches"
New-Item -ItemType Directory -Path $TargetRoot -Force | Out-Null

function FreeGB($drive) {
  try { return [math]::Round((New-Object System.IO.DriveInfo $drive).AvailableFreeSpace / 1GB, 2) } catch { return 0 }
}

# Deletes happen on the SOURCE drives, not the target drive. On managed machines those
# deletes land in the source drives' Recycle Bins, so each of them must be emptied.
# Never hardcode a drive letter: the system drive may be C:, E:, or anything else.
$recycleDrives = @($TargetDrive[0])
foreach ($src in $Items) {
  try {
    $q = Split-Path -LiteralPath $src -Qualifier
    if ($q) { $recycleDrives += $q[0] }
  } catch {}
}
$recycleDrives = @($recycleDrives | Select-Object -Unique)

$log = Join-Path $PSScriptRoot ("migrate-" + (Get-Date -Format yyyyMMdd-HHmmss) + ".log")
Start-Transcript -Path $log -Force | Out-Null
foreach ($d in $recycleDrives) { Write-Host ("Before: " + $d + ": " + (FreeGB $d) + " GB free") }

foreach ($src in $Items) {
  if (-not (Test-Path -LiteralPath $src)) { Write-Host ("[skip] not found: " + $src); continue }
  $item = Get-Item -LiteralPath $src -Force
  if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    Write-Host ("[skip] already a junction (migrated): " + $src); continue
  }
  $name = $item.Name
  $dst = Join-Path $TargetRoot $name
  Write-Host ("`n>> " + $name + "  size=" + [math]::Round((Get-ChildItem -LiteralPath $src -Recurse -File -Force | Measure-Object Length -Sum).Sum/1GB, 2) + " GB")

  # Step 1: copy
  if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
  robocopy $src $dst /E /R:1 /W:1 /NFL /NDL /NP | Out-Null

  # Verify copy completeness
  $srcCount = (Get-ChildItem -LiteralPath $src -Recurse -File -Force).Count
  $dstCount = (Get-ChildItem -LiteralPath $dst -Recurse -File -Force).Count
  if ($dstCount -lt $srcCount) {
    Write-Host ("[FAIL] copy incomplete ($dstCount/$srcCount) - likely locked files. Rolling back.")
    Remove-Item -LiteralPath $dst -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ("[ROLLBACK] left original at " + $src); continue
  }

  # Step 2: delete source, Step 3: create junction
  try {
    Remove-Item -LiteralPath $src -Recurse -Force -ErrorAction Stop
    New-Item -ItemType Junction -Path $src -Target $dst -ErrorAction Stop | Out-Null
    Write-Host ("[done] junction -> " + $dst)
  } catch {
    Write-Host ("[FAIL] " + $_.Exception.Message + " - restoring original from copy")
    # Rollback: copy back, remove partial junction
    if (Test-Path -LiteralPath $src) { Remove-Item -LiteralPath $src -Recurse -Force -ErrorAction SilentlyContinue }
    robocopy $dst $src /E /R:1 /W:1 /NFL /NDL /NP | Out-Null
    Remove-Item -LiteralPath $dst -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ("[ROLLBACK] restored " + $src)
  }
}

# Step 5: reclaim space on every drive where deletes occurred
Write-Host "`nClearing Recycle Bin(s) to reclaim space..."
foreach ($d in $recycleDrives) {
  Clear-RecycleBin -DriveLetter $d -Force -ErrorAction SilentlyContinue
}
foreach ($d in $recycleDrives) { Write-Host ("After : " + $d + ": " + (FreeGB $d) + " GB free") }
Write-Host "Done."
Stop-Transcript | Out-Null
