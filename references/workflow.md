# Detailed Workflow (with real-world numbers)

This walks the exact rescue that produced this skill: a 118 GB drive (the user-profile
drive) that had dropped to ~1.2 GB free, on a Windows machine with endpoint security
software. Use it as the concrete template; adapt paths/drives to the actual machine.

## Phase 0 — Analyze (read-only)

1. Check all drives' capacity and free space:
   ```powershell
   Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
     Select-Object DeviceID, @{n='TotalGB';e={[math]::Round($_.Size/1GB,2)}},
       @{n='FreeGB';e={[math]::Round($_.FreeSpace/1GB,2)}} | Format-Table
   ```
   This revealed C had 61 GB free, E ~320 GB free, F ~415 GB free — so *migrate* beats
   *delete* for caches.

2. Run `scan.ps1` on the full drive. It enumerates ~530k files / 92k dirs in a couple
   minutes and writes `scan-result.csv`.

3. Aggregate the CSV to find top hogs (example, depth-limited):
   ```powershell
   $rows = Import-Csv scan-result.csv | ForEach-Object {
     [PSCustomObject]@{ D=[int]$_.Depth; B=[long]$_.SizeBytes; P=$_.Path } }
   $rows | Where-Object { $_.D -le 4 } | Sort-Object B -Descending |
     Select-Object -First 20 | ForEach-Object { "{0,8:N2} GB  {1}" -f ($_.B/1GB), $_.P }
   ```
   Real top hogs found: `.lingma` 9.68G, `Downloads\GDesk` 9.17G, `Roaming\Cursor` 8.19G,
   `$RECYCLE.BIN.OLD0` 7.88G, `Local\Doubao` 7.34G, `Roaming\Tencent\xwechat` 7.13G,
   `.qoder-cn` 5.04G, `Documents\TeamTalk2.0` 4.97G, WSL `ext4.vhdx` 4.81G,
   `.continue\index` 3.83G, `Local\JetBrains` 3.63G.

   **Classification:** developer/AI-IDE caches + chat-app logs dominate; user *documents*
   are tiny. `Documents\TeamTalk2.0` (4.97G) is real project data → migrate, never delete.

## Phase 1 — Clean (safe deletes, confirm first)

Present the user an itemized table; get explicit confirmation. On this machine the safe
set was:
- `$RECYCLE.BIN.OLD0` 7.88G (old Recycle Bin dump; may need admin `takeown`/`icacls`).
- `Tencent\xwechat\log` 3.78G + `\update` 1.27G (logs + stale installers; chat history is elsewhere).
- `.continue\index` 3.74G, `.lingma\index` 3.44G (rebuildable AI indexes).
- 10 old Cursor agent versions 2.31G (keep newest).
- `AppData\Local\Temp\<random>` 1.82G.
- `npm-cache\_cacache` 0.74G.

**Result:** deleting freed the data, but **free space did NOT move** (1.19 → 1.55 GB).
See pitfalls #1 — the deletes had been redirected into `$RECYCLE.BIN`. Running
`Clear-RecycleBin -DriveLetter D -Force` released it → 14.43 GB, then 22.32 GB after the
OLD0 cleanup.

## Phase 2 — Migrate (junctions)

Migrate grow-only caches to the large F: drive. Run `migrate-via-junction.ps1` with the
target drive and the item list. Idempotent + rollback-safe.

**The junction gotcha (pitfall #2):** the first attempt used `cmd /c mklink /J` and ALL
junctions failed (even path-without-spaces), while `robocopy /MOVE` had already moved part
of the data → split/duplicate state. Fix: use `New-Item -ItemType Junction` (PowerShell
native). Re-verify it actually works on the target machine with a tiny test before a big run.

**App-process gotcha (pitfall #3):** Chrome and Doubao kept background processes after the
window closed, locking their data dirs. `Get-Process` showed `chrome*` (25 procs) and
`Doubao*` (15 procs) still alive. They must be killed (`taskkill /F /IM chrome.exe`) before
migrating those dirs, or the move splits.

**Final result:** 11 dirs junctioned to `F:\MigratedCaches\` (Doubao 5.30G, Qoder 5.04G,
IntelliJ 3.67G, Postman 1.64G, codex 1.32G, `.m2` 0.36G, npm 0.36G, Chrome-Cache 0.15G,
pip 0.05G, gradle/conda empty-but-ready). D: went from 1.19 GB to **43 GB free**.
Verify each junction with `Get-Item -Force` and check the `ReparsePoint` attribute + target.

## Verification checklist (run after every phase)
- Free space via 3 methods (DriveInfo, Get-PSDrive, CIM) — one can mislead.
- Every junction: exists, is a ReparsePoint, target on the other drive.
- Migrated dir file counts/sizes on the target match the original.
- No leftover partial copies in the target root (`<TargetDrive>\MigratedCaches`, or whatever
  `-TargetDrive` was set to) — it should contain only the migrated source dirs.
