# SysPulse

A native macOS system monitor (SwiftUI, macOS 14 Sonoma or later). It shows what is
using your CPU, memory, disk and network, what hardware you have, and how much
of it is free.

## Build and run

You need a Mac with **Xcode 15 or later** (or the Swift 5.9+ command-line tools).

**Option A – Xcode (best for development)**

1. Open `Package.swift` in Xcode (double-click it, or `open Package.swift`).
2. Pick the **SysPulse** scheme and **My Mac**, then press **⌘R**.

**Option B – build a real `.app`**

```bash
./build-app.sh
```

```bash
open build/SysPulse.app
```

To install it, drag `build/SysPulse.app` into `/Applications`. The app is a
universal binary (Apple silicon and Intel). Use `./build-app.sh --native` for a
faster build for this Mac only.

## Install on any Mac from Terminal

Paste this into Terminal on the Mac (macOS 14 Sonoma or later, Apple silicon or Intel):

```bash
curl -fsSL https://raw.githubusercontent.com/avinashchavan1/SysPulse/main/install.sh | bash
```

It downloads the source, builds SysPulse on that Mac, copies it to
`/Applications` (or `~/Applications` if you can't write there) and opens it.
Because the app is built locally, macOS doesn't show the "Apple could not
verify" warning. Run the same command again to update.

The first time, the Mac may not have Apple's free Command Line Tools. The
script then opens their installer; when it finishes, run the command again.

To build from a folder you already have (offline, or to try local changes)
instead of downloading, run `SYSPULSE_SOURCE=/path/to/SysPulse ./install.sh`.
If SysPulse is running from the folder being installed to, it is quit first;
copies running from anywhere else are left alone.

To uninstall (removes the app, its settings and its history):

```bash
curl -fsSL https://raw.githubusercontent.com/avinashchavan1/SysPulse/main/install.sh | SYSPULSE_UNINSTALL=1 bash
```

## Use it on other Macs without building

Build a disk image once:

```bash
./build-app.sh --dmg
```

Copy `build/SysPulse.dmg` to the other Mac (AirDrop, USB, shared folder), open it
and drag **SysPulse** onto **Applications**. It runs on any Mac with
**macOS 14 Sonoma or later**, Apple silicon or Intel.

**First launch on another Mac.** The app is ad-hoc signed (no paid Apple
Developer certificate), so macOS blocks the first open with "Apple could not
verify SysPulse…". To allow it, either:

- open **System Settings → Privacy & Security**, scroll down and click
  **Open Anyway** next to the SysPulse message, or
- run this once in Terminal on that Mac:

  ```bash
  xattr -dr com.apple.quarantine /Applications/SysPulse.app
  ```

After that it opens normally. macOS then asks once whether SysPulse may send
notifications (used for alerts).

**No warning at all** needs a Developer ID certificate (Apple Developer Program)
and notarization. The build script supports both:

```bash
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=syspulse ./build-app.sh --dmg
```

(Create the notary profile once with `xcrun notarytool store-credentials syspulse`.)

macOS notifications only work in the built `.app`. When run from Xcode or with
`swift run`, alerts show up as banners inside the window.

## Features

| Tab | What you get |
|---|---|
| **Overview** | Mac model, chip, cores (Performance + Efficiency), RAM, macOS, uptime · live CPU and memory with pressure · disk, network, battery and thermal at a glance · process table (sort by any column, search, Top 10 CPU, Top 10 Memory, My Processes) · Quit / Force Quit with confirmation · Reveal in Finder · Copy PID |
| **CPU** | Stacked User/System chart (1/5/10 min) · usage bar per core, labelled E/P · top 5 processes over time |
| **Memory** | Donut: App / Wired / Compressed / Cached / Free · memory pressure and swap charts · top 10 processes by memory |
| **Disk** | Every drive with free/used space and a low-space badge · live read/write speed · which processes are reading and writing |
| **Network** | Live download and upload · totals since launch · per-interface stats · which apps are using the network |
| **Battery & Thermal** | Charge, charging state, time remaining, health %, cycle count, capacity, temperature, voltage, power draw · 24 h charge chart · thermal (throttling) state |
| **History** | Last 24 h of CPU, memory, network and disk (kept between launches). Hover any moment to see which processes were busiest |

Also included:

- **Menu bar monitor:** icons with live values at the top of the screen: CPU %, memory %, upload/download, disk read/write, battery and a thermal warning that only appears when the Mac is hot. Choose which ones in Settings → Menu Bar. Click it for a panel with the top 5 processes and quit buttons. On a Mac with a notch, or with a menu bar manager (Bartender, Ice, Hidden Bar), make sure the item isn't hidden: ⌘-drag it to the right.
- **Alerts:** a notification when CPU stays above X% for Y seconds, when memory pressure turns critical, or when a drive is almost full. Each alert repeats at most once every 5 minutes.
- **CSV export:** processes and history (File menu, ⌘E and ⇧⌘E, or the toolbar).
- **Settings (⌘,):** refresh rate (1, 2 or 5 s), Light / Dark / System theme, compact view, what the menu bar shows, alert thresholds, and history on/off or clear.
- Hover tooltips on every time chart. The colors are chosen to stay distinguishable for color-blind users, and every status shows an icon and a label, not just a color.

## How it gets the data

Everything comes from macOS's own interfaces, with no helper tools to install:

- CPU: `host_processor_info` (per core)
- Memory: `host_statistics64`, plus the `vm.swapusage` and `kern.memorystatus_*` sysctls
- Hardware: `sysctl` (`hw.*`, `machdep.cpu.brand_string`) and `system_profiler`
- Processes: `/bin/ps` for every process, plus `proc_pid_rusage` and `proc_pidinfo` for exact CPU, memory footprint, threads and disk I/O
- Disk: IOKit `IOBlockStorageDriver` statistics and volume resource values
- Network: interface counters from `getifaddrs`, and per-app usage from Apple's `/usr/bin/nettop`
- Battery: `IOPowerSources` and the `AppleSmartBattery` registry entry
- History: `~/Library/Application Support/SysPulse/history.json`

## Known limits

- **Processes owned by other users (root, `_windowserver`, …)** show estimates from
  `ps` (marked 🔒), because macOS only lets a regular app read exact counters for
  your own processes. Quitting them needs `sudo kill <pid>` in Terminal; the app
  tells you this when it happens.
- **CPU and battery temperature** aren't readable by regular apps on current
  macOS, so the app shows macOS's thermal state (Normal, Fair, Serious or
  Critical) instead. Battery health uses the same capacity value as System
  Settings → Battery → Maximum Capacity.
- **Updates pause when nothing is on screen.** With the window closed, minimized
  or covered and the menu bar panel shut, SysPulse checks processes every 5 s
  (enough for alerts and history) instead of every second, and stops redrawing.
  It uses about 3–4% of one core in the background and about 10% with the
  Overview tab visible.
- The app is **not sandboxed**: it runs `ps`/`nettop` and can quit processes, so it
  isn't meant for the Mac App Store.
