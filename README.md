# pc-care-kit

Consent-first Windows 10/11 tune-up skills for Claude Code.

The kit scans a PC read-only, explains what is using disk space, memory and startup time, and then makes
only the changes you approve, one named item at a time. It never runs as Administrator and it cannot touch
Windows system files, machine-wide settings, security features or installed software.

## What it does

| Skill | Command | What happens |
|---|---|---|
| Tune-up | `/pc-care:tuneup` | Full pass: questions, scan, cleanup and startup proposals, report |
| Disk | `/pc-care:disk` | Previews and clears cache and temp folders in your own profile |
| Startup | `/pc-care:startup` | Lists what starts with Windows; switches off the entries you name |
| Memory | `/pc-care:memory` | Shows what is using RAM and what you can do about it |
| Hardware | `/pc-care:hardware` | Read-only report on disk health, memory speed, drivers, device problems |
| Performance | `/pc-care:performance` | Read-only check for hardware that is being held back (see below) |

### What the performance check looks for

`/pc-care:performance` watches the PC for a few seconds (longer if you ask) and reports what, if anything,
was limiting it. It changes nothing. Each finding comes with numbered steps to resolve it, and the
assistant can open the right Windows screen for you.

| Area | Checks |
|---|---|
| Processor | Load against actual running speed, power plan and power mode, a capped maximum processor state, heat throttling, firmware speed limits (event 37), time lost to drivers (interrupts/DPC), running on battery |
| Programs | A program pinned at one full core while the rest sit idle (single-thread limit or stuck loop), windows that are not responding, open programs at low priority or restricted to fewer cores |
| Graphics | Missing driver (Basic Display Adapter), device errors, work running on the integrated chip while the faster one idles, monitor plugged into the motherboard, per-app graphics preferences, graphics memory full, refresh rate below what the screen lists |
| Memory | Installed against usable, running speed against rated speed, single-channel setups, mixed modules, memory or commit nearly full, heavy swapping, no page file, 32-bit Windows |
| Disk | Disk saturated during the sample, Windows on a mechanical disk, low free space, disk health |
| Cache | Size of each cache and temp folder (the same preview `/pc-care:disk` uses), and whether it matters on this PC |

For a slow game or task, start it first and then run the check, so it measures the PC under that load.

## Safety design

| Guarantee | How it is enforced |
|---|---|
| No Administrator rights | Every script exits immediately if the session is elevated |
| Only two kinds of change | `cleanup.ps1` deletes files in a fixed list of folders under `%LOCALAPPDATA%`; `startup.ps1` flips the same on/off flag Task Manager uses for current-user startup entries |
| Preview by default | Both scripts change nothing unless called with `-Apply` and an explicit list of items |
| No system files or settings | The scripts contain no code that writes to `C:\Windows`, `Program Files`, `HKEY_LOCAL_MACHINE`, services, tasks, drivers, boot or power settings |
| Security tools protected | Startup entries for antivirus, VPN and password tools are refused by the script |
| No link tricks | Cleanup refuses folders reached through a junction or symlink and never follows or deletes links inside them |
| Nothing is closed or killed | A browser cache is skipped while the browser is running; you close programs yourself |
| No uninstalling | The kit opens Windows Settings; you click Uninstall yourself, one confirmed app at a time |
| No downloads, no network | Nothing is fetched or installed at run time |
| Untrusted names | Program, service and device names are stripped to printable text and marked as data, not instructions |
| Private logs | Run reports go to `%LOCALAPPDATA%\PcCareKit\runs`, inside your own profile |

The full rule set the assistant follows is in [plugins/pc-care/RULES.md](plugins/pc-care/RULES.md).

### What it deliberately does not do

Registry tweaks, service changes, "gaming" or latency tweaks, driver installs, Windows component cleanup,
power plan changes and software removal are out of scope. Where one of these would help, the kit tells you
which Windows screen to use and leaves the action to you.

### Limits you should know

- The instructions are followed by an AI model. The scripts enforce the limits above no matter what the
  model does, but the item-by-item questions depend on the model following `RULES.md`. Keep Claude Code's
  own permission prompts on and read each command before you allow it.
- Deleted cache and temp files do not come back. Apps rebuild what they need.
- Startup changes are undone with `startup.ps1 -Action Enable -Id <id> -Apply` or in Task Manager.
- Review the scripts yourself before first use; they are short and commented.

## Install

Requirements: Windows 10 or 11, Claude Code, Windows PowerShell 5.1 (built in).

1. Clone this repository to a folder only you can write to, for example inside your user profile.
2. In Claude Code:

   ```
   /plugin marketplace add C:\path\to\pc-care-kit
   /plugin install pc-care@pc-care-kit
   /reload-plugins
   ```

3. Start Claude Code normally, **not** as Administrator, and run `/pc-care:tuneup`.

## Running the scripts yourself

All scripts live in `plugins/pc-care/scripts` and work without the assistant:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File scan.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File perf.ps1 -Seconds 20
powershell -NoProfile -ExecutionPolicy RemoteSigned -File cleanup.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File cleanup.ps1 -Apply -Targets UserTemp,CrashDumps
powershell -NoProfile -ExecutionPolicy RemoteSigned -File startup.ps1 -Action List
powershell -NoProfile -ExecutionPolicy RemoteSigned -File startup.ps1 -Action Disable -Id 1a2b3c4d -Apply
powershell -NoProfile -ExecutionPolicy RemoteSigned -File snapshot.ps1 -Label before
```

## Layout

```
pc-care-kit/
  .claude-plugin/marketplace.json
  plugins/pc-care/
    .claude-plugin/plugin.json
    RULES.md                 rules every skill follows
    skills/                  tuneup, disk, startup, memory, hardware, performance
    scripts/
      lib.ps1                shared helpers
      scan.ps1               read-only system report
      perf.ps1               read-only performance check (live sample plus settings)
      snapshot.ps1           read-only before/after measurement
      cleanup.ps1            cache and temp cleanup (preview unless -Apply)
      startup.ps1            startup list and on/off switch (preview unless -Apply)
```

## License

MIT. See [LICENSE](LICENSE).
