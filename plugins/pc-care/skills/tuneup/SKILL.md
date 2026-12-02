---
name: tuneup
description: >
  Guided Windows 10/11 tune-up that never runs as Administrator: scans the PC read-only,
  explains what is using disk, memory and startup time, then makes only the changes the
  user approves item by item. Use for broad requests such as "my PC is slow", "tune up my
  Windows", "clean up my computer". Focused skills: disk, startup, memory, hardware, performance.
---

# Tune-up

**Before anything else, read `${CLAUDE_SKILL_DIR}/../../RULES.md` in full and follow it for the whole run.**
The scripts are in `${CLAUDE_SKILL_DIR}/../../scripts`. If `${CLAUDE_SKILL_DIR}` shows here as literal text,
it means the folder that contains this file. Call that scripts folder `<scripts>` below.

Run every script as:

```
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "<scripts>\<name>.ps1" <arguments>
```

Hard limits, repeated from the rules: no Administrator rights, no commands that change the system other
than `cleanup.ps1` and `startup.ps1`, no uninstalling, no closing programs, no downloads, and every change
approved by the user item by item.

## 1. Ask first

Ask, and wait for answers:

- What is bothering you: full disk, slow start, high memory use, general slowness, something else?
- What do you use this PC for?
- Is there any software or device you rely on that must be left alone?

Keep the answers in view for the rest of the run.

## 2. Measure and scan (read-only)

1. `snapshot.ps1 -Label before` and note the `RunId` it prints.
2. `scan.ps1 -RunId <RunId>`, then read the `report.json` it names.
3. `cleanup.ps1 -RunId <RunId>` (no `-Apply`: this is the preview).
4. `startup.ps1 -Action List -RunId <RunId>`.

## 3. Explain what you found

In plain language, covering only what the scan actually shows:

- Disk: free space per drive, and how much each cleanup target would free.
- Memory: how much is in use and which programs use the most.
- Startup: what starts at sign-in, which entries are on, which the kit can switch and which it cannot.
- Hardware notes from the report (memory below rated speed, old display driver, devices with a problem,
  disk health). These are for the hardware skill's "for you to do" list.

## 4. Propose, one group at a time

For each group, list the exact items, what each change does, the downside, and how to undo it. Then ask.

**Cleanup.** List each target with its size. Deleted cache files do not come back, though apps rebuild
them. The user names the targets to clean. Targets marked "skipped: ... is running" need the user to
close that program first, or stay skipped.

**Startup.** List each current-user entry that is on, with what it is. The user names the entries to
switch off. Entries flagged as updaters need their own separate yes. Entries flagged PROTECTED or
machine-wide cannot be changed by the kit.

Record exactly what was approved.

## 5. Apply only what was approved

- Cleanup: `cleanup.ps1 -Apply -Targets <approved,targets> -RunId <RunId>`
- Startup: first `startup.ps1 -Action Disable -Id <ids> -RunId <RunId>` (preview), show it, then the same
  command with `-Apply` once the user confirms the list is right.

Show the output of each command.

## 6. For you to do

Everything else is the user's to do with Windows' own tools. List only what applies:

| Topic | Where the user goes |
|---|---|
| Remove an app | Rules section 5: confirm one app by name, then `Start-Process ms-settings:appsfeatures` |
| Machine-wide startup entries | Task Manager > Startup apps |
| More disk cleanup (Windows temp, update leftovers, recycle bin) | Settings > System > Storage > Cleanup recommendations (`ms-settings:storagesense`) |
| Drivers and Windows updates | Settings > Windows Update (`ms-settings:windowsupdate`) |
| Memory below rated speed | Enable the XMP/EXPO profile in BIOS setup, following the PC maker's manual |

You may open one of these pages for the user with `Start-Process <ms-settings uri>` after they say yes.
Do not give registry tweaks, service changes or "performance" commands to paste.

## 7. Report

Run `snapshot.ps1 -Label after -RunId <RunId>` and report: what changed, what was skipped or refused,
what is left for the user, and how to undo the startup changes (`startup.ps1 -Action Enable -Id ... -Apply`
or Task Manager). Mention that startup changes take effect at the next sign-in.
