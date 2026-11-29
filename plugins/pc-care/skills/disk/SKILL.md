---
name: disk
description: >
  Frees disk space on Windows 10/11 without Administrator rights by clearing a fixed list
  of cache and temp folders in the user's own profile, after a preview and item-by-item
  approval. Use for "free up disk space", "my C: drive is full", "clean temp files",
  "what is using my disk".
---

# Disk cleanup

**Before anything else, read `${CLAUDE_SKILL_DIR}/../../RULES.md` in full and follow it for the whole run.**
The scripts are in `${CLAUDE_SKILL_DIR}/../../scripts` (if `${CLAUDE_SKILL_DIR}` shows as literal text, it
is the folder containing this file). Call that folder `<scripts>`. Run every script as:

```
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "<scripts>\<name>.ps1" <arguments>
```

Hard limits: no Administrator rights, no deleting anything except through `cleanup.ps1`, no closing
programs, no uninstalling, and the user chooses every target.

## 1. Preview (read-only)

1. `snapshot.ps1 -Label before`; note the `RunId`.
2. `cleanup.ps1 -RunId <RunId>` with no other arguments. Nothing is deleted.

## 2. Show the preview and ask

Present every target with its size and what it is:

| Target | What it holds |
|---|---|
| `UserTemp` | Temporary files older than one day |
| `CrashDumps` | Dumps written when an app crashed |
| `ErrorReports` | Windows Error Reporting archives |
| `ChromeCache`, `EdgeCache`, `FirefoxCache` | Browser cache only. History, passwords, cookies and sign-ins are not touched |
| `NpmCache`, `PipCache`, `NuGetCache` | Package download caches; packages re-download when needed |

Say that deleted files are gone for good and that files in use are left in place. Ask which targets to
clean; the user names them. A target marked "skipped: X is running" needs the user to close X themselves.

## 3. Apply

`cleanup.ps1 -Apply -Targets <approved,targets> -RunId <RunId>`

Pass only the targets the user named. Show the output.

## 4. If more space is needed

The scan's `Apps` list (run `scan.ps1 -RunId <RunId>` and read `report.json`) shows installed apps by size.
You may point out large ones, but removing software follows rules section 5: the user confirms one app by
name and uninstalls it themselves in Settings.

Other space the user can reclaim themselves, in Settings > System > Storage (`ms-settings:storagesense`):
Windows temp files, update leftovers, the recycle bin, and Storage Sense. Do not run `DISM`, `cleanmgr`
or any delete command for these.

Never suggest deleting or moving the user's personal files.

## 5. Report

`snapshot.ps1 -Label after -RunId <RunId>` and report the space actually freed and anything skipped.
