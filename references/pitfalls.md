# Pitfalls (expanded) — avoid repeating these

Each was hit during a real cleanup of a managed Windows machine. The symptom, the cause,
and the fix are given so they can be detected and avoided on the next machine.

## 1. Deletes do not free space (security software redirects to Recycle Bin)
- **Symptom:** you `Remove-Item` 14 GB, but free space stays flat; instead
  `D:\$RECYCLE.BIN` *grows* by ~that amount.
- **Cause:** endpoint security/DLP/EDR agents (Sangfor, CrowdStrike-style, etc.) intercept
  deletions and move the data into the Recycle Bin instead of unlinking it. npm may also log
  `[safe-delete][SAFE_DELETE_BULK_CONFIRM_REQUIRED]`.
- **Fix:** after any cleanup, run `Clear-RecycleBin -DriveLetter X -Force` (or the bundled
  `clear-recyclebin.ps1`) to actually reclaim the space.
- **Detection command:** compare `D:\$RECYCLE.BIN` size before/after a delete; if it jumps,
  the machine is intercepting deletes.
- **Undo note:** on these machines the Recycle Bin *is* the safety net. If the bin is too
  small to hold what you delete, the delete becomes permanent with no undo — warn the user.

## 2. Create junctions with PowerShell, not `cmd /c mklink`
- **Symptom:** migration "succeeds" but the source dirs are empty/broken and data is split.
- **Cause:** `cmd /c mklink /J <src> <dst>` silently fails in some PowerShell/execution
  contexts (even for paths without spaces). The script then proceeds to copy/delete as if
  the junction existed.
- **Fix:** always use `New-Item -ItemType Junction -Path <src> -Target <dst>`.
- **Verify first:** on a new machine, run a 2-line test (create a target dir, then
  `New-Item -ItemType Junction -Path <test> -Target <target>`) and confirm the ReparsePoint
  attribute before the big run.

## 3. Closing an app window ≠ process exit
- **Symptom:** migration of a cache skips/partially moves because files are locked.
- **Cause:** Chrome, Doubao, and similar keep background processes alive after the window
  closes (tray apps, updaters, renderers).
- **Fix:** before migrating an app's data dir, verify with
  `Get-Process -Name 'chrome*','Doubao*'` and, if present, `taskkill /F /IM chrome.exe`
  (etc.). Only then run the migration for that app.

## 4. `robocopy /MOVE` with locked files splits data
- **Symptom:** some files are on the target, some still in the source — inconsistent state.
- **Cause:** `/MOVE` deletes the source file only if it copied successfully; a locked file
  is skipped and remains in the source.
- **Fix:** copy first (`/E`), verify the target file *count* >= source count, THEN delete
  the source, THEN make the junction. The bundled `migrate-via-junction.ps1` does exactly
  this and rolls back on mismatch. Always re-verify counts after.

## 5. PowerShell scripts garble Chinese text
- **Symptom:** Chinese labels/strings in a saved `.ps1` print as mojibake.
- **Cause:** the console reads the script as the system ANSI codepage while the file is
  UTF-8.
- **Fix:** keep scripts ASCII/English (use English log labels like `[done]`, `[skip]`);
  reserve Chinese for the chat response. If Chinese must be in a script, save as UTF-8 *with
  BOM* or pass `-Encoding UTF8` where the cmdlet supports it.

## 6. `takeown /r` false "system cannot find the file"
- **Symptom:** `takeown /r /d y` prints an error yet the operation actually completed.
- **Cause:** recursive traversal hits stale/invalid entries and reports a spurious error on
  the way.
- **Fix:** ignore that specific message; judge success by (a) does the directory still exist,
  and (b) did disk free space change as expected.

## 7. Operations are slow on managed machines
- **Symptom:** a 16 GB cross-disk move takes 15–20 minutes.
- **Cause:** the security agent inspects every file on read/write.
- **Fix:** launch long scripts in the background and wait for the completion notification;
  do not poll or kill them mid-run.

## 8. Confirm destructive actions; never blindly nuke
- **Rule:** always show an itemized list and get explicit confirmation before deleting.
- **Never** delete `C:\Windows\WinSxS` or wipe all of `AppData`. Use analysis to locate the
  real hogs; prefer migration over deletion for caches the user still uses. Treat personal
  data (Documents, project folders) as migrate-only.

## 9. Cross-check free space with three methods
- A single free-space reading can mislead (cached, quota, shadow). Use:
  `[System.IO.DriveInfo]'D'.AvailableFreeSpace`, `Get-PSDrive D`, and
  `Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='D:'"`. Agree before trusting a result.
