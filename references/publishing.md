# Publishing This Skill to the WorkBuddy Market

WorkBuddy has an official open platform at **open.workbuddy.cn**. An individual developer
can publish a Skill so anyone can find and install it from the Skill market. Publishing
can be **free** — monetization is optional and still in limited beta at the time of writing.

## Prerequisites (one-time, done by the human — cannot be automated here)

1. Register / sign in at `open.workbuddy.cn`. Prefer using the same WorkBuddy account so
   assets and stats are linked.
2. Complete **developer certification**. "Individual" (实名 + 人脸) is enough to publish
   Skills / Experts / Connectors; only "Buddy Apps" need an enterprise entity.
   Note: the certified entity is fixed — switching subject later requires re-certification,
   and name / ID / phone / email must all match or face verification fails.
3. After approval, "发布管理" (Publish Management) appears in the sidebar.

## Packaging rules (these cause most rejections)

- **Only `.zip`, <= 3 MB.** This skill is ~10 KB, fine.
- **Package structure, max 2 levels:**
  ```
  windows-disk-cleanup/
  ├── SKILL.md          (required)
  ├── references/       (optional)
  └── scripts/          (optional)
  ```
  **The #1 rejection cause is an extra wrapper folder.** After unzipping, `SKILL.md` must be
  visible on the first level inside `windows-disk-cleanup/`, not
  `some-folder/windows-disk-cleanup/SKILL.md`. The `package_skill.py` output already has the
  correct shape — do not re-wrap it.
- **YAML frontmatter:** 2-space indentation, never Tabs; a space after every colon;
  lowercase `name` with hyphens only, and `name` must equal the folder name.
  Case-sensitive field names (`name` not `Name`). Commonly required:
  `name`, `description`, `description_zh`, `description_en`, `version`, `author`, `category`.
  `description` is the line users judge the skill by — state the problem and scenario, not
  vague "improves efficiency".
- **Scrub sensitive data before zipping.** No API keys, passwords, cookies, tokens, internal
  hostnames, usernames, or machine-specific absolute paths (e.g. `D:\Users\<name>\...`).
  Use `$env:USERPROFILE` in scripts and generic drive letters in examples. This is more
  important than the size limit — once published, the package is public.
- Never include real user data, logs, or CSV output from a scan.

## Listing info (filled in on the web form, parsed from the package)

- Market display name: clear purpose, <= 15 characters, no "test" / "final" wording.
- Category / service category: choose accurately (e.g. 效率工具 / 开发工具), wrong ones get returned.
- Avatar: square **512x512 PNG/JPG, <= 500 KB**.
- Version like `v1.0.0`, plus a one-line intro.

## Steps

发布管理 → 技能 → 创建 → upload zip (platform auto-parses and generates a Skill ID) →
fill listing info → 提交审核. Official review is ~7 working days (often much faster).
Once approved it becomes searchable/installable market-wide. "更新版本" publishes updates.

If the upload reports a format error, **do not re-upload blindly**: read the error, fix that
one field/file, re-zip, upload again. Most rejections are pure formatting, not content.

## Monetization (optional, decide carefully)

- Free = leave payment off; anyone installs for free.
- Paid = one-time purchase OR monthly subscription.
- **The payment mode cannot be changed after publishing.** Choose once. A stable,
  low-maintenance skill fits one-time; a skill needing ongoing updates fits subscription.
- To receive payouts, "收入变现" additionally requires: certified developer, no violations,
  and >= 1 approved Skill/Expert, then a payout account (ID photos + WeChat signing).

## Before submitting — final checklist

- [ ] Unzip locally and confirm `SKILL.md` is at the first level of the folder.
- [ ] No personal paths / usernames / machine names / credentials anywhere in the package.
- [ ] YAML: 2-space indent, no Tabs, spaces after colons, all required fields present.
- [ ] Scripts use `$env:USERPROFILE` and a parameterized `-TargetDrive`; no hardcoded drive letters.
- [ ] Destructive actions are gated behind explicit user confirmation and clearly documented,
  because this skill deletes/moves files and will run on other people's machines.
- [ ] Test-install the zip into a clean WorkBuddy profile and run one real task.
