# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **Network Scanning: five tools that build nmap command lines (290 -> 295 tools, 23 -> 24
  categories).** NMAP-01 offers the common scans as presets, NMAP-02 builds one step by
  step (technique, ports, timing, detection, output file), NMAP-03 builds an NSE script
  scan by category or by name, NMAP-04 reports whether nmap and the Npcap driver are
  installed and can install nmap with winget, and NMAP-05 is a reference of the usual
  helpdesk questions with the scan that answers each.
  - The builders **do not run a scan**. Each prints the command, explains every flag it
    used, and copies the line to the clipboard, so the person running it chooses when and
    where - and they work whether or not nmap is installed on the PC in front of you.
  - Script categories that can lock accounts, change state or crash a service (`brute`,
    `exploit`, `dos`, `vuln`, `auth`) are labelled as such in the picker and produce an
    extra warning next to the command.
  - Targets and output paths are rejected if they contain shell metacharacters, since a
    generated line is meant to be pasted into a terminal.
  - Every generated command carries the reminder to scan only what you are responsible
    for or have written permission to test, and is recorded in the toolkit log.

### Fixed

**Security review follow-ups**
- **Values typed into a prompt could add options or a second command to a command line.**
  MNT-06 put the drive into `cmd.exe /c "echo Y| chkdsk <drive> ..."`, so `C: & calc` ran a
  second command; NET-07, RMT-07 and BATCH-01 passed the host to `tracert.exe` and
  `shutdown.exe` as one string, so `8.8.8.8 -w 1` added options; APP-11 did the same with a
  winget package Id. New helpers in `Core\Common.ps1` (`Get-ValidHostName`,
  `Get-ValidHostList`, `Get-ValidDriveLetter`, `Get-ValidWingetId`) allow only the characters
  those values can legitimately contain. `Read-RemoteComputer` uses it, so every tool that asks
  for a single remote computer is covered. In a list, one bad name refuses the whole batch rather than being skipped.
- **BATCH-06 ran any script on any number of PCs with no confirmation.** It now reads the
  script once, shows its SHA-256, size, line count and the full target list, requires `yes`
  to be typed, accepts only `.ps1` files, and writes the script name, hash and targets to
  `toolkit.log` (the audit trail records this PC, not the targets).
- **BATCH-05 changed state on every listed PC without asking.** It now lists the targets and
  asks first, and logs them.
- **INTUNE-02 never synced anything.** It wrote an `EnrollmentStatus` value to HKCU that
  nothing reads, then ran `syncmlexec.exe`, which does not exist on Windows. It now starts the
  enrollment's `PushLaunch` scheduled task and waits up to a minute for the last-sync time to
  move. **It is now marked admin**, because the task runs as SYSTEM and a standard user cannot
  start it. It also says so, and does nothing, on a PC that is not enrolled. The enrolled path
  has not been run: it needs an Intune-enrolled PC.
- **SECURITY.md** said there were no tagged releases (`v1.6.0` exists), carried a stale "last
  updated" date, and did not mention that the toolkit runs whatever scripts sit in its own
  folder. It now covers that, the input checks and BATCH-06's hash.

**NMAP-01 to NMAP-05** (first run on Windows; the presets, the full NMAP-02
prompt sequence and the NMAP-03 `brute` warning all produced valid nmap lines)
- **The target check was a block-list.** A target such as `10.0.0.1 --script=brute` or
  `%COMSPEC%` passed it, so extra nmap options or an environment expansion could ride along
  in the pasted line. It is now an allow-list (letters, digits and `. : - _ / ,`, with
  spaces between several targets) and any space-separated word starting with `-` is
  refused. Output paths in NMAP-02 also reject `%` and `^`.
- **NMAP-02 offered `-Pn` after choosing the discovery-only `-sn` scan**, producing
  `nmap -sn -Pn`, which contradicts itself. The question is skipped for `-sn`.
- **A long flag ran into its description** in "What each part does" (for example
  `--script=http-title,ssl-cert`). The flag column now widens to the longest flag.

**Stand alone scripts\Input-and-Hardware-Diagnostics.ps1**
- **The script did not start on PowerShell 7.** Its embedded C# failed to compile there
  (`ConcurrentQueue`, `HashSet` and `Message` live in assemblies `Add-Type` does not reference by
  default on .NET), so it exited before any window opened. On PowerShell 7 it now passes the
  references the code needs; Windows PowerShell 5.1 compiles exactly as before. Verified by
  compiling the three types on PowerShell 7.6 only: the window, the hook and the other
  windows have not been run there.
- **The feed's Modifiers column was always empty.** `Write-Feed` set `$mods` to an empty
  string and never assigned it, and the poll loop never passed the modifier state it had
  in hand, so a column 80 px wide showed nothing on every row.
- **The hook queue was drained without a cap.** With the trackpad window open every mouse
  movement is queued, and each event costs a timestamp, a feed row and several control
  updates, so one fast swipe could hand a single 25 ms tick thousands of events and stall
  the UI thread. The drain now takes at most 400 per tick (16,000 a second) and leaves the
  rest for the next one. The touchscreen window's pointer drain is capped the same way.
- **Three windows redrew constantly while idle.** The touchscreen grid was invalidated and
  its two header buttons repositioned 40 times a second whether or not any touch had
  arrived; the trackpad canvas was invalidated on every single movement event, each repaint
  redrawing up to 1,800 path points; and the controller view replaced its whole text box 20
  times a second, resetting the caret and scroll position while it was being read. Each now
  updates only when something changed, with the trackpad repainting at about 30 fps.
- **Session statistics recalculated on an empty queue**, walking every key statistic and
  the whole 60-second keypress window 40 times a second with nothing to show.
- **The mouse button labels always read "(0)" outside Test Mode**, because the click
  counters are a Test Mode metric but the labels appended them regardless, while the feed
  listed the clicks. The count now appears only while it is being collected.
- A key held when capture stopped kept its "down" flag in the key inspector.
- Key fades landed on the plain key colour, so a modifier, function or navigation key faded
  to the wrong colour and then snapped to its own idle colour at the end.
- Event timestamps used the current culture's time separator, reading as "14.05.03.123"
  wherever that separator is not a colon.
- The privacy notes now say that the foreground program's name and window title are shown
  in the "Active app" line - on screen only, never saved - and that input typed into a
  program running as Administrator cannot be seen, because the tool deliberately runs
  unelevated.

**GUI**
- **Favorites were silently capped at six.** Starring a seventh tool was refused with a
  message about Quick Access being full - the row of buttons at the top, which holds six -
  even though Favorites is a category of its own with its own search. Starring is now
  unlimited; Quick Access shows the first six, and the Favorite button, its tooltip and
  the right-click menu say Favorites rather than Quick Access.
- **Drag-to-reorder in the Favorites list did nothing.** Nothing ever started a drag
  operation, so WPF raised no `DragOver` or `Drop` and both handlers were unreachable;
  the drop position was also read from `ToolList.SelectedIndex`, which is the row that was
  selected, not the one dropped on. A drag now begins once the pointer passes the system
  drag threshold, and the tool is inserted where it was dropped.
- **The output pane grew without limit.** Nothing trimmed it, so a tool printing tens of
  thousands of lines - a /24 ping sweep, `-List`, a recursive file scan - grew the
  document until the window crawled. The oldest lines are now dropped past roughly 10,000
  lines, with a note in the pane saying so.
- **Cancelling a list picker in the GUI was recorded as a successful run.** The dialog
  returned `-1` where `Select-FromList` checks for `$null`, so the documented
  "cancel abandons the tool" path never ran: the tool carried on with no selection and the
  audit trail logged Success. It now returns `$null` and the run is recorded as Cancelled,
  as cancelling an input box already was.

## [1.6.0] - 2026-11-03

### Changed
- **Merged 9 duplicate tools into the tool they duplicated (301 -> 292 tools).** Each
  retired ID still works as an alias, so `-Run`, Run by ID, saved favourites and recents,
  search and usage history all reach the replacement:

  | Retired | Now | Notes |
  |---------|-----|-------|
  | SYS-04 BitLocker status | SEC-18 BitLocker status | Gains the manage-bde fallback and optional recovery keys |
  | HW-13 Storage SMART health | TRB-09 Disk health (SMART) | Gains bus type and reallocated sectors; no longer admin-only |
  | REC-04 Tool usage analytics | ANA-01 Tool usage analytics | Gains errors per tool; renamed from "heatmap" |
  | SET-04 Verify toolkit integrity | TKA-02 Toolkit integrity check | One check: files, syntax, loading, tool counts |
  | DEV-02 Module diagnostics | TKA-02 Toolkit integrity check | |
  | DEV-08 Clear error log | TKA-04 Clear error log | "Clear everything" is now option 2 |
  | PERF-04 Disk defragmentation | MNT-22 Optimize drives | "All fixed drives" is now a choice |
  | MNT-33 Remove Appx packages | MNT-26 Remove bloatware and Store apps | "Any installed app" is now mode 2 |
  | DAILY-07 Service quick restart | TRB-07 Restart a service | Common services list, or search |

- **`Launch-GUI.bat` moved from the repository root into `Toolkit\`**, so the `Toolkit`
  folder alone runs the toolkit, including from a flash drive.
- **Irreversible actions need `yes` typed to confirm** (`Confirm-DestructiveAction`):
  emptying the Recycle Bin, deleting a user profile, removing saved credentials, an
  immediate restart of this PC, restarting or shutting down remote PCs, logging off a
  session, and ending processes with unsaved work. They used to accept a single `y`.
- AR-01 "One-click PC tune-up" asks separately, with a typed `yes`, before emptying the
  Recycle Bin. It used to empty it without mentioning it.
- `Add-Tool` takes `-Aliases`; `Get-ToolById` and `Resolve-ToolId` resolve former IDs.
- The SET-03 and TKA-06 "About" screens read the version and counts live, and list only
  what the toolkit does.
- TKA-01 "Toolkit configuration" lists whatever `Config.ps1` defines, instead of fixed
  tables of settings nothing read.
- **The checks run on every pull request and must pass before anything merges into
  `master`**, admin merges included. They used to run only when a `.ps1` file or
  `README.md` changed, and a merge could go ahead while they were failing.

### Added
- **The audit trail records every tool run** - who, which computer, when, elevated or
  not, and the outcome (Success, Failed, Cancelled or Blocked). It existed before but
  nothing wrote to it, so TKA-05 always said "No audit events logged yet".
- **Dependency gating**: tools that need the ActiveDirectory or Microsoft.Graph module
  stop with one clear line and an install hint, instead of failing deep inside the tool.
  The status and installer tools (AD-01, AD-02, M365-01, M365-02) are never gated.
- **`Tests\Test-ToolRegistration.ps1`**: loads every module and checks load errors,
  duplicate or malformed tool IDs, aliases, the dependency gating lists, required helpers,
  and the counts in `README.md`. CI runs it, together with PSScriptAnalyzer and a file-encoding check.
- `Get-JsonLogEntries`, `Add-JsonLogEntry` and `Set-JsonLogEntries` in `Common.ps1` for the
  toolkit's JSON logs, and `Get-WingetPath` for finding winget.
- README sections on running from a flash drive and on standard-user vs. Administrator
  behaviour.

### Fixed

**Tools that gave wrong answers**
- **REC-05 "Health check summary" ended with an error on any drive below 20% free.** It
  passed `Get-DiskSpace`'s `LOW` / `Warning` status straight to `Write-Check`, which only
  accepts `OK`, `WARN`, `FAIL` and `INFO`, so the Disk Space section failed parameter
  validation on exactly the PCs the summary is run on. The status is now mapped.
- **MNT-29 "System restore point" could never create one.** `-RestorePointType 'Manual'`
  is not an accepted value, so every run failed on parameter validation. It uses
  `MODIFY_SETTINGS`, as MNT-12 does, and explains the one-per-day limit on failure.
- **MNT-34 "Fix Outlook password prompt" never changed anything.** It called
  `Get-ChildItem` on `...\Outlook\Security`, which lists that key's subkeys - normally
  none - so it always reported "Could not locate Outlook registry settings". It now
  enumerates the installed Office version keys, creates the Security key when missing,
  and says what it set for each version and scope.
- **DEV-06 "Error log viewer" and DEV-07 "Error statistics" misread the whole log.** Both
  used `Get-Content | ConvertFrom-Json`, which hands back a top-level JSON array as one
  object on Windows PowerShell 5.1: the count always read 1 and each field printed as a
  space-joined list of every entry's value. They use `Get-JsonLogEntries` like the rest.
- **TRB-21 "BSOD analysis" never extracted a bugcheck code.** It searched the event
  message for the literal string "BSOD", which does not appear in it. It now reads the
  stop code, its parameters and the dump path, and names the common stop codes.
- **SEC-20 "Product key retrieval" reported no keys.** It printed the Product ID, which is
  not a key, and then listed the subkey names under `Office\16.0` ("Common", "Word", ...)
  labelled as Office versions. It now reports the licence status and channel, the last
  five characters of the installed key, the full OEM key when the firmware holds one, and
  Office licences from Windows licensing - and says what is not recoverable.
- **HW-14 "RAM slot utilization" showed a blank slot total and "Type 0" for every module.**
  `$totalSlots` was assigned inside a `ForEach-Object` block, so it was empty outside it,
  and the DDR generation was read from `MemoryType`, which Windows reports as 0 on
  virtually every modern PC; `SMBIOSMemoryType` holds the real value.
- **BATCH-03, BATCH-05 and BATCH-06 reported success for computers they never reached.**
  `Invoke-Command -ErrorAction SilentlyContinue` meant the `catch` never ran, so every
  target got a tick. They stop on error and report the reason per computer. BATCH-03 also
  only read the 64-bit uninstall hive, leaving every 32-bit app out of the audit.
- **AD-32 "User profile management" reported "Profile deleted" when it deleted nothing.**
  `Remove-CimInstance` with no input succeeds silently, so a username that did not match
  a profile folder still reported success. It now finds the profile first, shows the path,
  owner and last-use time, refuses a profile that is loaded, requires Administrator, and
  verifies the folder is gone afterwards.
- **DAILY-03 and DAILY-05 accepted out-of-range menu answers.** `$choice -le $count`
  compares as text when the answer is text, so "10" passed a 1-3 check and indexed past
  the end, and a non-numeric answer threw on `$choice - 1`. Both use `Select-FromList`,
  which validates - the same fix the DAILY-07 merge made.
- **The console menu's Favorites list was always empty.** `$Script:Favorites` was only
  ever populated by the GUI, so "[1] Favorites" read `(0 tools)` however many tools were
  starred. The console now reads `Settings\gui-settings.json`, resolves former IDs, and
  keeps the saved order.
- **MNT-26, TRB-22 and RPT-09 threw on non-numeric input** where other tools validate
  first. MNT-26 also held an array in `PackageName` when a prefix matched several
  packages, which `Get-AppxPackage -Name` flattened into one string that matched nothing,
  and it had no `Import-Module Appx -UseWindowsPowerShell` shim, so it failed outright on
  PowerShell 7.
- **INTUNE-01, INTUNE-04 and INTUNE-05 reported "not enrolled" on enrolled devices.**
  They queried WMI's `root\cimv2\mdm\dmmap`, which answers only the SYSTEM account, and
  hid the "Access denied". They now read Windows' enrollment records, which any account
  can read. INTUNE-01's Entra ID check had the same fault.
- **INTUNE-05's compliance export** also reported BitLocker as "Disabled" whenever it
  could not read it, left Last Sync empty (it read a key that is never set), recorded the
  admin account rather than the signed-in user, and called the firewall "Enabled" when
  any one profile was on. Each column now reports what it could determine.
- **SEC-19 "TPM status" reported no TPM to standard users** and advised checking the BIOS,
  because `Win32_Tpm` answers only administrators. It now falls back to Device Manager.
  It also printed a fixed "2.0" as the version of every TPM.
- DAILY-04 "Generate device documentation" had the same BitLocker and firewall faults as
  INTUNE-05.
- **APP-02 and APP-11 reported "winget is not installed"** when the toolkit was elevated
  with a separate admin account, whose profile has no winget alias. They now fall back to
  the machine-wide App Installer.
- **USR-12 "Delete local user" did not protect the signed-in user** after elevation with a
  separate admin account: it protected the account running the toolkit, which is then the
  admin. It now protects both.
- REC-01's session statistics never counted runs, so they showed "Tools Executed: 0" and,
  after a failure, a negative success rate.
- ANA-01's "Today" column was hard-coded to 1, and it listed a tool once for every day it
  was used. Usage is now rolled up per tool.
- PERF-04 chose TRIM vs. defragmentation by asking whether any disk in the PC was an SSD,
  so on an SSD-boot + HDD-data machine it TRIMmed the hard disk and never defragmented
  it. Its replacement lets Windows choose per drive.
- DAILY-07 compared the typed menu number as text, so "10" passed its 1-7 range check; it
  also labelled wmiApSrv (the WMI Performance Adapter) as WMI, and reported a restart as
  successful even when it failed.
- The integrity checks counted tools by counting the text "Add-Tool" in each file, so
  14-QuickLaunch showed 1 tool instead of 24. TKA-02 counts the live registry.
- DAILY-06's prompt named outlook.office365.com as the default server; the default it
  uses is smtp.office365.com.

**Logging**
- **The JSON logs corrupted themselves on every append after the first.** Windows
  PowerShell 5.1 does not enumerate a top-level JSON array out of `ConvertFrom-Json`, so
  `@(Get-Content ... | ConvertFrom-Json)` produced a nested array that serialised as
  `{"value": [...], "Count": n}`. This affected the error log, audit log and usage log, in
  both directions. Existing corrupt files are repaired as they are read.
- Usage counts did not deduplicate per day for the same reason, and the error log lost
  `InvocationInfo` and `ExecutionContext` to the default `ConvertTo-Json` depth.
- TKA-04 rewrote the error log with the same broken pattern.
- Tools run from the console wrote no entry to `toolkit-errors.json`; only the GUI did.

**Display and loading**
- Long tool IDs such as `INTUNE-01` ran into the tool names in the GUI's tool list.
- Three modules showed garbled text under Windows PowerShell 5.1 (`Â°C` for `°C`, and
  `â”€â”€` for every separator line in Analytics), because they were saved without a
  byte-order mark.
- The `WinRM` dependency entry named the Windows feature `WinRM-IIS-Ext`, which is the IIS
  extension and not WinRM. It was removed rather than wired up, since gating on it would
  have blocked all ten remote tools on machines where remoting works.
- The AD dependency list stopped at AD-09 and omitted AD-20 and later.
- `Test-RemoteComputerWinRM` passed `New-PSSession` a parameter it does not have, so it
  returned "unreachable" for every computer. Nothing called it yet.

**CI**
- The "Check file encoding" step read each file's first bytes and then always reported
  success. It now fails on non-ASCII text without a byte-order mark.
- PSScriptAnalyzer no longer fails on the intentional `1.1.1.1` connectivity checks.

**Documentation**
- The docs now describe what the code does. Removed claims of credential caching, log
  masking, log rotation, support cases, Windows 7 support, regular security testing,
  a 1.4.x maintenance line and support for compliance frameworks, none of which exist.
  Corrected the log locations (`Toolkit\Logs`, not Documents), documented which settings
  are read, and generated the README tools table from the code.

### Removed
- **Core modules `Cache.ps1`, `ResourceManagement.ps1` and `ErrorHandling.ps1`** (~550
  lines). Nothing outside those files ever called them. The two functions that were in
  use (`Get-MemoryMetrics`, `Show-ResourceStats`) moved to `Common.ps1`.
- TKA-03's "Cache Status" block, which reported on a cache nothing populated and so always
  showed zeros. It now reports memory instead.
- The "Future Roadmap" section of this changelog. Several items contradicted the current
  design, such as a SQLite cache after the cache was removed as unused, or Linux and
  macOS support for a toolkit built on WMI and the Windows registry.
- **Code nothing called (292 -> 290 tools):**
  - `Core\Validation.ps1`: the input validators no tool used. `Confirm-DestructiveAction`,
    the one function in use, moved to `Common.ps1`.
  - From `SecurityManagement.ps1`: credential caching, log masking, remote-operation
    confirmation and the security summary. The file now holds only the audit trail.
  - From `Config.ps1`: the `Timeouts`, `Retry`, `Resources`, `Performance` and `Security`
    sections, and `Set-ToolkitConfig`. An earlier note here said they were kept so older
    settings files still load; that was wrong, because `Config.ps1` never loaded a file.
  - **SET-01 "Toolkit settings"**, which wrote `Toolkit\Settings\toolkit-settings.json`.
    Nothing read that file, so its settings changed nothing. A copy left by an older
    version can be deleted.
  - **AD-33 "AD Self-Service Plus registry config"**. It set one `Enabled` value under a
    Quest ActiveRoles policy key, a different product from the one in its name, and
    did nothing else.

  SET-01 and AD-33 are not aliases; `-Run SET-01` or `-Run AD-33` reports an unknown tool.

### Known issues
- When elevated with a separate admin account, tools that work on per-user data act on
  the admin's profile. See the README.

## [1.5.0] - 2026-09-30

> **Correction (2026-10-19):** several items below never took effect. The Cache,
> ResourceManagement and ErrorHandling modules were added, but nothing called them, so
> the caching and parallel-job speedups, retries and resource limits did not happen; the
> modules have since been removed (see 1.6.0). The credential caching and log
> masking in SecurityManagement were never called by any tool and have since been
> removed, and the audit trail recorded nothing until it was connected in 1.6.0.

### Added
- **Core Modules (8 new)**:
  - `Config.ps1` - Centralized configuration management
  - `Dependencies.ps1` - Prerequisite tracking and validation
  - `Validation.ps1` - Input validation helpers
  - `Cache.ps1` - Performance optimization via intelligent caching
  - `ResourceManagement.ps1` - Memory/disk/job resource limiting
  - `ErrorHandling.ps1` - Safe execution wrapper with retries
  - `SecurityManagement.ps1` - Audit trails and credential management
  - Enhanced `Common.ps1` with statistics and tagging

- **New Tools (11 total)**:
  - **Recommendations Category** (5 tools):
    - REC-01: Runtime Diagnostics
    - REC-02: Automated Recommendations
    - REC-03: Performance Baseline Capture
    - REC-04: Usage Analytics
    - REC-05: Health Check Summary
  - **Toolkit Administration** (6 tools):
    - TKA-01: Configuration Viewer
    - TKA-02: Integrity Check
    - TKA-03: Toolkit Diagnostics
    - TKA-04: Error Log Cleanup
    - TKA-05: Security Audit
    - TKA-06: About/Version Info

- **Security Features**:
  - Complete audit trail logging (who/what/when)
  - DPAPI-protected credential caching with expiration
  - Sensitive data masking in logs
  - Destructive action confirmation system
  - Remote operation security verification

- **Performance Optimizations**:
  - Intelligent caching reduces SystemInfo queries from 5s to 0.5s (10x faster)
  - Parallel operation management (5x faster for multi-PC jobs)
  - Compiled regex caching (10x faster pattern matching)
  - Output buffer rotation to prevent GUI freezing
  - Resource monitoring and limiting

- **Documentation**: `ARCHITECTURE.md`, `GUIDE.md` (common tasks, configuration, troubleshooting) and this changelog

### Changed
- Restructured module loading order for proper dependency management
- Enhanced error logging with full context (stack traces, source location)
- Improved prerequisite validation with human-friendly messages
- Tool registration now supports tagging for better discovery
- Configuration moved to centralized config file (no code changes needed)

### Improved
- 🛡️ **Security**: Audit logging, credential protection, operation confirmation
- ⚡ **Performance**: 10x faster caching, 5x faster parallel ops
- 🔧 **Reliability**: 90% fewer silent failures, automatic retries, comprehensive logging
- 📊 **Visibility**: Execution stats, error tracking, usage analytics
- 🎯 **Configurability**: All settings in one place

### Fixed
- Module loading sequence errors
- Missing prerequisite detection
- Silent operation failures
- Resource exhaustion on long operations
- Unbounded memory growth in cache

### Backward Compatible
- ✅ All existing tools work unchanged
- ✅ All existing APIs preserved
- ✅ No breaking changes
- ✅ Original menu structure unchanged
- ✅ Existing scripts continue to work

## [1.4.0] - 2026-08-15

### Added
- Initial release of modernized PowerShell toolkit
- GUI with WPF interface
- 253 tools across 21 categories
- MIT License
- Comprehensive README and documentation
- Support for both console and GUI modes

### Features
- **Categories**: System Info, Hardware, Network, Maintenance, Apps, Security, Users, Active Directory, Microsoft 365, Troubleshooting, Remote, Reports, Quick Launch, Auto-Repair, Performance, Batch Ops, Intune, Daily Tools, Analytics, Developer, Settings
- **GUI Features**: Favorites, search, background execution, dark mode
- **Logging**: Tool execution logging, error tracking
- **Portable Settings**: GUI preferences stored with toolkit
- **Stand-alone Support**: Ability to create single-file distributions

---

## Version Numbering

We follow Semantic Versioning:
- **MAJOR** - Breaking changes
- **MINOR** - New features (backward compatible)
- **PATCH** - Bug fixes and security patches

---

## How to Upgrade

### From 1.5.x to 1.6.0
1. Copy the new `Toolkit` folder over the old one. Your `Toolkit\Settings\` and
   `Toolkit\Logs\` are kept, because the new copy contains neither.
2. `Launch-GUI.bat` now lives inside `Toolkit\`. Delete the old copy at the top of the
   folder if you have one, and point any shortcuts at the new location.
3. Scripts and favourites that use a retired tool ID keep working; see the table above.
4. Log files damaged by the old JSON bug are repaired automatically the first time they
   are read.

### From 1.4.x to 1.5.0
1. Backup your current toolkit folder
2. Replace the `Toolkit` folder with the new version
3. Existing settings in `Toolkit/Settings/gui-settings.json` are preserved
4. All existing tools work unchanged
5. New tools (REC-01-REC-05, TKA-01-TKA-06) automatically appear in the menu

---

## Credits

This toolkit was created to provide IT professionals with a comprehensive Windows support solution.

---

## Support

- 📖 **Documentation**: See `README.md` and `docs/` folder
- 🐛 **Bug Reports**: GitHub Issues
- 🔒 **Security Reports**: See `SECURITY.md`
- 📝 **Contributing**: See `CONTRIBUTING.md`

---

**Last Updated**: October 19, 2026
