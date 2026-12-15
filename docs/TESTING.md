# Manual test checklist

Run this from a clone of the repository on a Windows PC, in PowerShell.

## Why this file exists

The changes merged in #16 to #20 were written without a PowerShell host available, so
none of that code had ever been executed when it merged. CI does run on Windows, but it
only parses each file and dot-sources every module to check that tools register: it never
runs a tool's `-Action` block. So load-time correctness is proven and run-time behaviour
is not, and that gap is what this checklist closes.

Everything below is expected to pass. Anything that does not is a bug worth reporting
with the exact error text.

## Start with the automated checks

```powershell
.\Tests\Test-ToolRegistration.ps1
```

Expect `PASSED`, with 295 tools in 24 categories matching `README.md`.

```powershell
.\Toolkit\HelpdeskToolkit.ps1 -List
```

Expect 295 rows, including `NMAP-01` to `NMAP-05` under Network Scanning.

## Tools to exercise

Run each from the console menu or with `-Run <ID>`.

### NMAP-01, Basic scan builder (new)

Try **Top 20 UDP ports** (a two-flag preset) and **Host discovery only** (a one-flag
preset). Both should list every flag with its meaning, and copy the command to the
clipboard.

*Wrong looks like:* flag names showing as `-` and `s`. PowerShell's `@()` does not wrap a
lone array, so `@(@('-sn','meaning'))` collapses into two strings instead of one pair.
The preset table holds hashtables to avoid this; seeing single characters means that
regressed.

### NMAP-02, Advanced scan builder (new)

Run the whole sequence once: technique, ports, timing, the four yes/no toggles, output
file, target. Check the finished command is valid nmap. Six or seven prompts in a row is
longer than any other tool in the kit - worth noting if it feels tedious in practice.

### NMAP-03, NSE script builder (new)

Pick the `brute` category and confirm the extra warning appears beside the command. Then
enter this as the target:

```
10.0.0.1 & calc
```

It must be **refused**. Generated commands are meant to be pasted into a terminal, so a
target carrying shell metacharacters would run as a second command on the operator's own
machine. The same check covers the output path in NMAP-02.

### NMAP-04, nmap status and install (new)

On a PC without nmap it should say so and offer the winget install; on one with nmap it
should report the path, version and Npcap driver state.

### REC-05, Health check summary

Previously ended with a parameter-validation error on any drive below 20% free, because
`Get-DiskSpace` returns `LOW` / `Warning` while `Write-Check` only accepts
`OK`/`WARN`/`FAIL`/`INFO`. The Disk Space section should now print in full.

### SEC-20, Product key retrieval (elevated)

Should report licence status, channel, the last five characters of the installed key and
the OEM firmware key. It used to print the Product ID, which is not a key, followed by a
list of Office registry subkey names.

### TRB-21, BSOD analysis

Only meaningful on a PC that has minidumps. Should extract real stop codes; it used to
find none, because it searched the event message for the literal text `BSOD`.

### MNT-29, System restore point (elevated)

Should create a restore point. It previously failed every time on an invalid
`-RestorePointType`.

### DEV-06 and DEV-07, error log viewer and statistics

Run a tool that fails first so the log has several entries. Both should report the real
count; they used to say 1 however many there were, and print each field as a
space-joined list of every entry's value.

### GUI (`Toolkit\Launch-GUI.bat`)

- Star 7 or more tools. The 7th must be **accepted** and Quick Access must stay at 6.
- Drag a favourite to the top of the Favorites list, close the window, reopen it, and
  confirm the new order persisted to `Toolkit\Settings\gui-settings.json`.
- Cancel a list picker in any tool that shows one. The run should be recorded as
  **Cancelled**, not Success (check with TKA-05).

The drag-to-reorder is new code using `DragDrop.DoDragDrop` and visual-tree hit testing,
and has never run. If it misbehaves, the fallback is Move up / Move down items on the
right-click menu, which need no hit testing.

### Stand-alone input diagnostics

`Toolkit\Stand alone scripts\Input-and-Hardware-Diagnostics.ps1`

- Start capture and confirm the **Modifiers** column fills. It was always blank.
- Open the trackpad window and swipe hard: the path should keep up.
- Open the touchscreen window, which opens maximized, and confirm Close and Reset sit at
  the right-hand edge of the header.
- Confirm the mouse button labels no longer read `(0)` while the feed lists clicks.

## Do not run these during testing

On a working PC, skip the tools that change state: MNT-02 empties the Recycle Bin, MNT-26
removes Store apps, USR-12 deletes a local user, AD-32 deletes user profiles, NET-04
resets the network stack. Test those on a virtual machine.

## When something fails

Note the tool ID, what you did and the exact error. The toolkit records failures itself:

- `Toolkit\Logs\toolkit-errors.json` - full error context, which DEV-06 formats
- `Toolkit\Logs\toolkit.log` - the action log
- TKA-05 - the audit trail, including whether a run ended Success, Failed or Cancelled

`docs/CHANGELOG.md` describes every change under `[Unreleased]` and `[1.6.0]`, including
what each fix was meant to correct.

## Known follow-ups, deliberately not done

Each of these changes the tool counts in `README.md` that the registration test enforces,
so they were left out of the fixes above:

- MNT-29 is now a working duplicate of MNT-12 and could be retired into it via `-Aliases`.
- AD-32 only touches local profiles but sits in the Active Directory category, so the
  test forces it to be gated on an RSAT module it never uses.
- SEC-20 and AD-32 check `Test-IsAdmin` inside the tool instead of taking `-Admin`, so
  the GUI does not grey them out for a standard user.
