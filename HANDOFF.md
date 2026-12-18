# SysPulse: handoff notes

Hand this to the next Claude session along with the repo.

## Where things stand

Status as of 2026-12-19: **builds, runs and has been checked on a real Mac** (MacBook Pro M1 Pro,
macOS 27.2, Xcode with Swift 6.4, tools-version 5.9 / Swift 5 mode). Universal binary
(arm64 + x86_64, minimum macOS 14.0); the Intel slice was run under Rosetta.

Fixed in the first Mac session:
- Compile error: a local named `internal` in `MemoryMonitor` (reserved word).
- Launch crash: `Table` cells (NSTableView-backed) don't inherit `@Environment(MetricsStore.self)`
  on current macOS. `ProcessIcon` now reads `MetricsStore.shared`. Don't add `@Environment`
  reads inside Table cells.
- Overview content taller than the window (top and bottom clipped): the cards row uses
  `.fixedSize(vertical:)`, and SwiftUI measures the window's minimum size at minimum width, where
  card text wraps per character. Cards now have min widths. Keep a min width on anything that
  is `fixedSize` vertically outside a ScrollView.
- CPU use: SwiftUI keeps a closed window's view graph alive, and re-diffing ~870 Table rows each
  second cost ~17% CPU with no window open. `MetricsStore` now publishes heavy data (process
  rows, process series, live chart buffer) only while the main window or the menu bar panel is
  on screen (`WindowVisibilityReporter`, occlusion based), without row animations, and samples
  processes every 5 s while hidden. Measured: ~3–4% hidden, ~10% with Overview visible.
- Reopening: clicking the Dock icon after closing the window now reopens it
  (`applicationShouldHandleReopen` + an `openWindow` action captured by the menu bar label).
- History never reached disk when the app was killed (saves were every 5 min, and SIGTERM skips
  `willTerminate`). Now saves every minute and SIGTERM goes through `NSApp.terminate`.
- Battery: newer macOS moved `DesignCapacity`/`AppleRawMaxCapacity` into `BatteryData` and
  dropped `Temperature`. Parser reads both places; health uses `NominalChargeCapacity` (matches
  System Settings). Added "Mac power use" from `PowerTelemetryData.SystemPowerIn`.
- Network per-app names: `nettop` truncates them; names now come from the app list or `ps`.
- Smaller fixes: "Zero KB" → "0 KB"; chart x-axis labels no longer clipped at the edges;
  Quit/Force Quit buttons no longer truncate; shorter core text ("10 cores (8P + 2E)");
  last selected tab is remembered (`selectedTab` default).

Added in that session (user requests):
- Menu bar strip with SF Symbol icons and live values (CPU, memory, up/down, disk R/W, battery,
  thermal warning only when hot), rendered to a template image (`MenuBarImageCache`) because
  `MenuBarExtra` labels only show one image and one text. Settings has a Menu Bar tab.
- App icon (`scripts/make-icon.swift` → `Resources/AppIcon.icns`).
- `./build-app.sh --dmg` makes `build/SysPulse.dmg` for other Macs; `DEVELOPER_ID` and
  `NOTARY_PROFILE` env vars sign and notarize when an Apple Developer account is available.

Not verified by hand (the test machine's menu bar manager hid the status item, and the window
sat on another Space, so clicks weren't possible): the menu bar dropdown panel, the Quit / Force
Quit confirmation dialogs, Send Test Alert, and the CSV save panel. Their code was reviewed.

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

- Notarization needs the owner's Developer ID (script support is in place, untested)
- A privileged helper so the app can read exact numbers for root processes and quit them
- Launch at login (`SMAppService.mainApp`)
