# scan.ps1 - READ-ONLY disk usage scanner. Never modifies, moves, or deletes.
# Produces a CSV of every directory's size so you can find the biggest space hogs.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scan.ps1 -Path "D:\" -OutputCsv scan-result.csv
#   powershell -NoProfile -ExecutionPolicy Bypass -File scan.ps1 -Path $env:USERPROFILE -MaxDepth 6
param(
  [string]$Path = ".",
  [string]$OutputCsv = "scan-result.csv",
  [int]$MaxDepth = 8
)

$ErrorActionPreference = 'SilentlyContinue'
$stack = New-Object System.Collections.Stack
$stack.Push(@($Path, 0))

$rows = @()
while ($stack.Count -gt 0) {
  $top = $stack.Pop()
  $dir = $top[0]; $depth = $top[1]
  # Sum files directly in this dir
  $bytes = 0
  foreach ($f in [System.IO.Directory]::EnumerateFiles($dir)) {
    try { $bytes += ([System.IO.FileInfo]$f).Length } catch {}
  }
  # Push subdirectories (skip reparse points to avoid symlink/junction loops)
  if ($depth -lt $MaxDepth) {
    foreach ($sub in [System.IO.Directory]::EnumerateDirectories($dir)) {
      try {
        $attr = ([System.IO.File]::GetAttributes($sub))
        if (($attr -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
          $stack.Push(@($sub, $depth + 1))
        }
      } catch {}
    }
  }
  $rows += [PSCustomObject]@{ Path = $dir; Depth = $depth; SizeBytes = $bytes; SizeGB = [math]::Round($bytes/1GB, 4) }
}

$rows | Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Encoding UTF8
Write-Host ("Scanned to " + $OutputCsv + " (" + $rows.Count + " directories)")
