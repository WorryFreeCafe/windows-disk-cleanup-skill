# Windows Disk Cleanup Skill

安全清理 Windows 磁盘空间的 WorkBuddy Skill：只读分析定位空间占用，确认后才删除可重建的垃圾，并用 NTFS 目录联接（junction）把持续增长的缓存迁移到大容量盘。

源于一次真实救盘：118 GB 的用户目录盘只剩约 1 GB 可用。特别适配**装了终端安全管控软件的办公电脑**——这类机器上删除文件往往只是被移入回收站，并不会真正释放空间。

## 工作原理

```
磁盘快满了？
 ├─ Phase 0  分析（只读）  scan.ps1 生成目录体积 CSV，绝不修改文件
 ├─ Phase 1  清理（需确认） 仅删除日志、旧更新包、过期索引、临时文件等可重建内容
 └─ Phase 2  迁移（长期方案） 用 junction 把缓存搬到更大的盘，原路径照常可用
每次删除后（尤其是管控机器）→ 清空回收站，空间才真正释放
```

安全底线：

- 分析阶段全程只读；删除前必须向用户列出清单并得到明确确认。
- 绝不删除 `C:\Windows\WinSxS`，也不盲目清空整个 `AppData`。
- 迁移脚本幂等、失败可回滚，不会留下搬了一半的状态。

## 快速开始

```powershell
# 1. 只读扫描，输出目录体积清单
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/scan.ps1 -Path "D:\" -OutputCsv scan-result.csv

# 2. 把持续增长的缓存迁到大盘（路径会保留为 junction）
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/migrate-via-junction.ps1 `
  -TargetDrive "F:" `
  -Items @("$env:USERPROFILE\.m2", "$env:USERPROFILE\AppData\Local\npm-cache")

# 3. 管控机器上删除后清空回收站，真正释放空间
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/clear-recyclebin.ps1 -DriveLetter D
```

## 目录结构

```
windows-disk-cleanup/
├── SKILL.md                       # Skill 定义、完整工作流与关键坑位
├── scripts/
│   ├── scan.ps1                   # 只读目录体积扫描 → CSV
│   ├── migrate-via-junction.ps1   # 幂等、可回滚的缓存迁移
│   └── clear-recyclebin.ps1       # 清空指定盘回收站并报告空间变化
└── references/
    ├── workflow.md                # 详细步骤与真实数据
    ├── pitfalls.md                # 8 个踩坑点与检测命令
    └── publishing.md              # 发布到 WorkBuddy 技能市场的规范
```

## 本地安装

把本仓库内容放到用户级 Skill 目录即可：

```
~/.workbuddy/skills/windows-disk-cleanup/
├── SKILL.md
├── scripts/
└── references/
```

之后在 WorkBuddy 中提到「磁盘快满了」「把缓存迁移到别的盘」等需求时会自动触发。

## 已知坑位（摘要）

1. 管控软件会把删除重定向到 `$RECYCLE.BIN`——删除后必须清空回收站才释放空间。
2. 创建 junction 用 PowerShell `New-Item -ItemType Junction`，不要用 `cmd /c mklink /J`（某些上下文会静默失败）。
3. 关掉应用窗口不等于进程退出；迁移浏览器/AI 工具数据前先用 `Get-Process` 检查后台进程。
4. `robocopy /MOVE` 遇到被占用文件会拆散数据，迁移后要核对文件数和体积。
5. 管控机器上每次文件操作都会被扫描，16 GB 跨盘迁移可能需要 15–20 分钟。

完整说明见 [`references/pitfalls.md`](references/pitfalls.md)。

## 发布到技能市场

参见 [`references/publishing.md`](references/publishing.md)：打包为不超过 3 MB 的 zip、`SKILL.md` 必须位于包内第一层、发布前清除所有个人路径与敏感信息。发布与审核由开发者在 `open.workbuddy.cn` 手动完成。
