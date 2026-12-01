# clear-recyclebin.ps1 - Empties a drive's Recycle Bin and reports before/after free space.
# On managed machines, deletes are redirected into the Recycle Bin and do NOT free space
# until this runs. Run it after any cleanup that used Remove-Item.
#
# Usage (ASCII only to avoid console encoding issues):
#   powershell -NoProfile -ExecutionPolicy Bypass -File clear-recyclebin.ps1 -DriveLetter D
param(
  [char]$DriveLetter = 'D'
)

function FreeGB($d) {
  try { return [math]::Round((New-Object System.IO.DriveInfo $d).AvailableFreeSpace / 1GB, 2) } catch { return 0 }
}

$before = FreeGB $DriveLetter
Write-Host ("Before: " + $before + " GB free on " + $DriveLetter + ":")
Clear-RecycleBin -DriveLetter $DriveLetter -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
$after = FreeGB $DriveLetter
Write-Host ("After : " + $after + " GB free on " + $DriveLetter + ":")
Write-Host ("Reclaimed this run (approx) = " + [math]::Round($after - $before, 2) + " GB")
