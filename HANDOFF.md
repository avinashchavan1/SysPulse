# SysPulse: handoff notes

Status as of 2026-12-18. Hand this to the next Claude session along with the repo.

## Where things stand

- **The code is written; it has never been compiled.** The first session ran on Linux, with no
  Xcode or Swift toolchain. Every `.swift` file passes a syntax parse (tree-sitter-swift), but
  nothing has been type-checked or run.
- **Next step:** build it on a Mac, fix any compile errors, run it, and check every tab.

## What was asked for (agreed scope = v1 + v2, all at once)

A native Mac app that shows:
- which processes use the most CPU and RAM
- how many CPU cores and how much RAM the Mac has, and how much is free
- a standard tab plus graphical tabs

Extras the user approved, all built:
1. Menu bar monitor
2. Quit / Force Quit
3. Alerts
4. Disk tab
5. Network tab
6. Battery and thermal tab
7. 24-hour history
8. CSV export
9. Light/dark mode and a compact view

## First steps on the Mac

```bash
cd SysPulse
swift build 2>&1 | grep -E "error|warning: .*deprecated" | head -50
```

Fix the errors and repeat. Then:

```bash
./build-app.sh && open build/SysPulse.app
```

Or open `Package.swift` in Xcode and press ⌘R.

### Checklist once it runs
- [ ] Overview: hardware card shows the real chip, cores (P + E) and RAM; process table updates every second; sorting, search, Top 10 and My Processes all work
- [ ] Quit and Force Quit: a confirmation appears, and root-owned processes show the "sudo kill" message
- [ ] CPU: stacked chart, per-core bars labelled E/P, top-5 process lines keep their color
- [ ] Memory: donut numbers roughly match Activity Monitor's Memory tab
- [ ] Disk: volumes are listed; read/write speed moves while copying a big file
- [ ] Network: speeds move; the per-app table fills in (it uses `nettop`, so check the CSV parsing against real output)
- [ ] Battery: on a laptop, health, cycles and temperature look sane; on a desktop, the "no battery" text shows
- [ ] History: points appear every 10 s; hovering shows top processes; data survives a relaunch
- [ ] Menu bar item shows CPU/RAM; its dropdown works; closing the window keeps the app running
- [ ] Alerts: the "Send Test Alert" button in Settings works; real notifications only appear in the built `.app`
- [ ] Settings: changing the refresh rate, theme or compact mode takes effect straight away
- [ ] CSV export from the File menu (⌘E / ⇧⌘E)

## Places most likely to break the build or misbehave

- **Swift 6 / strict concurrency:** the package uses tools-version 5.9 (Swift 5 language mode) on
  purpose. `MetricsStore` is deliberately **not** `@MainActor`: it does its own thread hops with
  `DispatchQueue.main.async`. If Xcode complains, prefer small fixes over making it `@MainActor`.
- `ProcessActions` and `CSVExporter` call AppKit (`NSAlert`, `NSSavePanel`) from nonisolated
  functions. These should only be warnings in Swift 5 mode.
- `BatteryMonitor`: CF bridging (`list as NSArray`, `source as CFTypeRef`).
- `ProcessMonitor.resourceUsage`: the `proc_pid_rusage` pointer rebinding. On Apple silicon,
  `ri_user_time` is in Mach ticks and gets converted using `MachTime.nanosPerTick`.
- `NetTop.sample()`: parses `nettop -P -d -x -L 2 -s 1 -J bytes_in,bytes_out` as CSV. The column
  layout is assumed (the process label `name.pid` sits just before `bytes_in`). Check it against
  real output.
- `NetworkMonitor` uses 32-bit `if_data` counters with wrapping subtraction. That's fine for
  per-second deltas.
- `TimeSeriesChart`: `.annotation(... overflowResolution:)`, `.chartXSelection`, and
  `ChartProxy.plotFrame` (in MemoryView) all need macOS 14.
- `MenuBarExtra(isInserted:)` is bound to the `menuBarEnabled` setting.

## Layout

```
Package.swift            SwiftPM executable target, macOS 14+, links AppKit/IOKit/UserNotifications
build-app.sh             swift build -c release, wraps the binary in SysPulse.app, ad-hoc codesign
Resources/Info.plist     bundle id local.syspulse.app (a real bundle is needed for notifications)
Sources/SysPulse/
  App/SysPulseApp.swift  @main: Window "main", Settings, MenuBarExtra; AppDelegate starts the store
  Monitors/              raw data collection (no UI)
    SystemInfoReader     sysctl + system_profiler (marketing name)
    CPUMonitor           host_processor_info, per-core deltas
    MemoryMonitor        host_statistics64, Activity Monitor-style breakdown, swap, pressure
    ProcessMonitor       /bin/ps for all processes, plus libproc for your own (CPU, footprint, threads, disk I/O)
    DiskMonitor          IOBlockStorageDriver byte counters, volume capacities
    NetworkMonitor       getifaddrs counters; NetTop = per-app usage via /usr/bin/nettop
    BatteryMonitor       IOPowerSources + AppleSmartBattery registry
    ProcessActions       quit/force-quit (NSRunningApplication, then kill), reveal, copy
  Store/
    MetricsStore         @Observable single source of truth; Timer → sampler queue → apply on main
    SamplingEngine       owns the monitors; builds a Snapshot
    HistoryStore         24 h JSON persistence in Application Support, downsampling
    AlertManager         CPU / memory-pressure / low-disk rules, 5 min cooldown; Notifier
    CSVExporter          processes and history to CSV via NSSavePanel
  Support/               Models, Fmt (formatting), Palette (chart colors), Prefs (UserDefaults keys)
  Views/                 one file per tab + Components, TimeSeriesChart, MenuBarView, SettingsView
```

## Design decisions to keep

- **Chart colors** come from a fixed categorical order (blue, orange, aqua, yellow, magenta, …)
  that's checked for color-blind safety. Status colors (good/warning/serious/critical) are
  reserved for state and always shown with an icon and a label.
- A process keeps its chart color while it stays in the top 5 (`slotOwners` in MetricsStore).
- `nettop` runs only while the Network tab is open (begin/end sampling counters).
- Not sandboxed and not for the App Store: the app needs `ps`, `nettop` and `kill`.
- User rule: don't push anything new without first showing the user what was built
  (screenshots or a preview).

## Ideas for later (not started)

- App icon (there is none yet)
- Universal binary (`--arch arm64 --arch x86_64`) and notarization, for sharing the app with others
- A privileged helper so the app can read exact numbers for root processes and quit them
- Launch at login (`SMAppService.mainApp`)
