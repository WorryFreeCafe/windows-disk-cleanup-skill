---
name: windows-disk-cleanup
description: This skill should be used when a Windows user reports a nearly-full disk, asks how to free up space, or wants to move cache/tool directories to another drive. It covers safe read-only analysis, deletion on managed/corporate machines where endpoint security software intercepts deletes (files are redirected to the Recycle Bin instead of freeing space), and transparent cache migration via NTFS directory junctions. Use it for "磁盘快满了", "清理磁盘", "C/D盘空间不足", "把缓存迁移到别的盘", and similar requests.
description_zh: 安全清理 Windows 磁盘空间：只读分析定位空间占用，删除日志/索引等可重建垃圾，并用 NTFS 目录联接把开发缓存透明迁移到大容量盘。特别适配装了终端安全管控软件的办公电脑（删除会被转入回收站，需清空才真正释放空间）。
description_en: Safely free Windows disk space with read-only analysis, confirmation-gated cleanup of rebuildable junk, and transparent cache migration to a larger drive via NTFS junctions. Includes hard-won fixes for managed corporate PCs where endpoint security software redirects deletes into the Recycle Bin.
version: 1.0.0
author: community
category: 效率工具
agent_created: true
---

# Windows Disk Cleanup (Safe, Managed-Machine Aware)

## Overview

A workflow for safely freeing disk space on Windows, built from a real rescue of a
118 GB user-directory drive that had dropped to ~1 GB free. It has three phases:
**analyze** (read-only), **clean** (delete safe junk), and **migrate** (move grow-only
cache/tool dirs to a bigger drive via junctions so they keep growing elsewhere).

The defining lesson: on many corporate/managed Windows machines, a security/DLP/EDR
agent intercepts file deletions. A delete does **not** free space — the data is moved
into `$RECYCLE.BIN` and only released when the Recycle Bin is emptied. The skill bakes
in this behavior and other gotchas so the same traps are not hit twice.

## When To Use

- User says disk is nearly full, space is insufficient, or asks how to clean up.
- User wants caches (npm, maven `.m2`, gradle, conda, pip, browser, AI IDEs) moved off
  the system drive to a larger secondary drive.
- Target is Windows. The user directory / profile likely lives on a small system drive.

## Workflow Decision Tree

```
Disk low?
 ├─ Phase 0 Analyze: run scan.ps1 (READ-ONLY, never modifies). Identify top space hogs.
 ├─ Phase 1 Clean:  delete only safe junk (logs, old update packages, stale indexes,
 │                  temp, Recycle Bin leftovers). ALWAYS confirm with user first;
 │                  never touch WinSxS or all of AppData blindly.
 └─ Phase 2 Migrate: for grow-only caches, use migrate-via-junction.ps1 to move them to
                    a bigger drive with a junction in the original path (apps see no change).
After ANY delete on a managed machine → run clear-recyclebin.ps1 to actually reclaim space.
```

## Phase 0 — Analyze (read-only, mandatory first step)

Run `scripts/scan.ps1` to produce a CSV of directory sizes. It never writes or deletes.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/scan.ps1 -Path "D:\" -OutputCsv scan-result.csv
```

Then aggregate by depth to find the biggest folders (see the example in references/workflow.md).
Typical hogs on a developer machine: `.lingma`, `.continue`, `.qoder-cn`, `AppData\Local\Doubao`,
`AppData\Local\JetBrains`, `AppData\Roaming\Tencent`, `Downloads`, WSL `ext4.vhdx`, `node_modules`.

**Cross-check free space with three methods** before and after any operation:
`[System.IO.DriveInfo]'D'.AvailableFreeSpace`, `Get-PSDrive D`, and
`Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='D:'"`. One method can mislead.

## Phase 1 — Clean (delete only safe items; confirm first)

Candidate classes (verify sizes on the actual machine):
- Old Recycle Bin leftovers: `D:\$RECYCLE.BIN.OLD0` (may need admin `takeown`/`icacls`).
- App logs / stale update packages: `AppData\Roaming\Tencent\xwechat\log`, `\update`.
- Rebuildable AI indexes: `.continue\index`, `.lingma\index`.
- Old versions of tools: e.g. `Cursor\...\cursor-agent-worker\...\versions` (keep newest).
- Temp leftovers: `AppData\Local\Temp\<random>`.
- npm cache: `AppData\Local\npm-cache\_cacache`.

Rules:
- **Never** delete `C:\Windows\WinSxS` or blindly wipe `AppData`.
- **Always** show the user the itemized list and get confirmation before deleting.
- Prefer migration (Phase 2) over deletion for caches the user still uses.

## Phase 2 — Migrate (junction; the long-term fix)

For caches that will keep growing (npm, `.m2`, gradle, conda, pip, browser cache, AI IDE
data), move them to a larger drive with a junction so the original path keeps working:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/migrate-via-junction.ps1 `
  -TargetDrive "F:" `
  -Items @("$env:USERPROFILE\.m2", "$env:USERPROFILE\AppData\Local\npm-cache", ...)
```

The script copies to `<TargetDrive>\MigratedCaches\<name>`, deletes the source, and creates
a junction at the original path. It is **idempotent** (skips already-migrated items) and
**rolls back** if a step fails, so it never leaves a half-moved state.

## CRITICAL Pitfalls (read before acting)

These were discovered the hard way. Encoding them prevents repeating hours of rework.

1. **Deletes do not free space on managed machines.** Endpoint security software redirects
   `Remove-Item` into `$RECYCLE.BIN`. After cleaning, free space stays flat and the Recycle
   Bin grows. **Always run `clear-recyclebin.ps1` (or `Clear-RecycleBin -DriveLetter X -Force`)
   after deletes** to actually reclaim. npm may surface `SAFE_DELETE_BULK_CONFIRM_REQUIRED`.
   Detect by checking if `D:\$RECYCLE.BIN` size increases right after a delete.

2. **Create junctions with PowerShell, not `cmd /c mklink`.** `New-Item -ItemType Junction
   -Path <src> -Target <dst>` is the reliable form. `cmd /c mklink /J` silently fails in
   some execution contexts and produces a broken/empty migration. (See references/workflow.md.)

3. **Closing an app window ≠ process exit.** Chrome, Doubao, and similar keep background
   processes. Verify with `Get-Process` (e.g. `chrome*`, `Doubao*`) and `taskkill /F /IM`
   before migrating their data dirs, or files stay locked.

4. **`robocopy /MOVE` with locked files splits data.** Moved files land on the target;
   locked files remain in the source → an inconsistent half-state. Always verify
   completeness (file count + size match) after a move and keep a restore step.

5. **PowerShell scripts garble Chinese text.** The console may read a saved UTF-8 script as
   ANSI. Write ASCII/English labels inside scripts; keep human-readable Chinese in chat only.

6. **`takeown /r` lies with "system cannot find the file".** This is a harmless false warning
   when traversing stale entries. Judge success by whether the directory still exists and by
   the disk-space delta, not by that message.

7. **Operations are slow on managed machines.** Every file is inspected by security software;
   a 16 GB cross-disk move takes 15–20 min. Run in the background and wait for the completion
   notification — do not poll frantically.

8. **Confirm destructive actions explicitly**, and warn the user when the Recycle Bin is
   unavailable (too small to hold the deleted data) so a delete becomes permanent with no undo.

## Resources

### scripts/
- `scan.ps1` — read-only directory-size scanner; outputs a CSV, never modifies anything.
- `migrate-via-junction.ps1` — idempotent, rollback-safe cache migration via NTFS junctions.
- `clear-recyclebin.ps1` — empties a drive's Recycle Bin and reports before/after free space.

### references/
- `workflow.md` — detailed step-by-step walkthrough, real numbers, and the junction gotcha.
- `pitfalls.md` — expanded explanations and detection commands for each pitfall above.
- `publishing.md` — how to publish this skill to the WorkBuddy open-platform market,
  including package/YAML rules, sensitive-data scrubbing, and review requirements.

To share the skill with other people, read `references/publishing.md`, then package with
`scripts/package_skill.py` from the skill-creator. A ready-to-upload zip is produced on
the Desktop. Publishing itself (developer certification, upload, review) is done by the
human on `open.workbuddy.cn`.
