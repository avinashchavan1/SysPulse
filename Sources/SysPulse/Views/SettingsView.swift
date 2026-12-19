import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(MetricsStore.self) private var store

    @AppStorage(Prefs.refreshInterval) private var refreshInterval = 1.0
    @AppStorage(Prefs.appearance) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(Prefs.compactMode) private var compact = false
    @AppStorage(Prefs.menuBarEnabled) private var menuBarEnabled = true
    @AppStorage(Prefs.menuBarShowCPU) private var showCPU = true
    @AppStorage(Prefs.menuBarShowRAM) private var showRAM = true
    @AppStorage(Prefs.menuBarShowNetwork) private var showNetwork = true
    @AppStorage(Prefs.menuBarShowDisk) private var showDisk = false
    @AppStorage(Prefs.menuBarShowBattery) private var showBattery = false
    @AppStorage(Prefs.menuBarShowThermal) private var showThermal = true

    @AppStorage(Prefs.alertCPUEnabled) private var cpuAlert = true
    @AppStorage(Prefs.alertCPUThreshold) private var cpuThreshold = 90.0
    @AppStorage(Prefs.alertCPUDuration) private var cpuDuration = 30.0
    @AppStorage(Prefs.alertPressureEnabled) private var pressureAlert = true
    @AppStorage(Prefs.alertDiskEnabled) private var diskAlert = true
    @AppStorage(Prefs.alertDiskThreshold) private var diskThreshold = 10.0

    @AppStorage(Prefs.historyEnabled) private var historyEnabled = true

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            menuBar.tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }
            alerts.tabItem { Label("Alerts", systemImage: "bell.badge") }
            history.tabItem { Label("History", systemImage: "clock") }
        }
        .frame(width: 520, height: 420)
    }

    private var general: some View {
        Form {
            LaunchAtLoginSection()
            Section("Updates") {
                Picker("Refresh every", selection: $refreshInterval) {
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("5 seconds").tag(5.0)
                }
                .onChange(of: refreshInterval) { store.scheduleTimer() }
            }
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) { AppearanceMode.current.apply() }
                Toggle("Compact view", isOn: $compact)
            }
        }
        .formStyle(.grouped)
    }

    private var menuBar: some View {
        Form {
            Section {
                Toggle("Show SysPulse in the menu bar", isOn: $menuBarEnabled)
            } footer: {
                Text("While the menu bar item is on, SysPulse keeps running after you close its window.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Show in the menu bar") {
                Toggle(isOn: $showCPU) { Label("CPU usage", systemImage: "cpu") }
                Toggle(isOn: $showRAM) { Label("Memory used", systemImage: "memorychip") }
                Toggle(isOn: $showNetwork) { Label("Upload / download speed", systemImage: "network") }
                Toggle(isOn: $showDisk) { Label("Disk read / write speed", systemImage: "internaldrive") }
                Toggle(isOn: $showBattery) { Label("Battery level", systemImage: "battery.75percent") }
                    .disabled(!store.battery.hasBattery)
                Toggle(isOn: $showThermal) { Label("Thermal warning (only when your Mac is hot)", systemImage: "thermometer.high") }
            }
            .disabled(!menuBarEnabled)
        }
        .formStyle(.grouped)
    }

    private var alerts: some View {
        Form {
            Section("CPU") {
                Toggle("Alert when CPU stays high", isOn: $cpuAlert)
                LabeledContent("Above \(Int(cpuThreshold))%") {
                    Slider(value: $cpuThreshold, in: 50...100, step: 5).frame(width: 220)
                }
                .disabled(!cpuAlert)
                Stepper("For \(Int(cpuDuration)) seconds", value: $cpuDuration, in: 10...600, step: 10)
                    .disabled(!cpuAlert)
            }
            Section("Memory & Disk") {
                Toggle("Alert when memory pressure is critical", isOn: $pressureAlert)
                Toggle("Alert when a drive is almost full", isOn: $diskAlert)
                Stepper("Less than \(Int(diskThreshold))% free", value: $diskThreshold, in: 5...30, step: 5)
                    .disabled(!diskAlert)
            }
            Section {
                HStack {
                    Button("Send Test Alert") { store.sendTestAlert() }
                    Spacer()
                    if !Notifier.isAvailable {
                        Text("Build the .app to get macOS notifications. In-app banners still work.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !store.recentAlerts.isEmpty {
                    ForEach(store.recentAlerts.prefix(5)) { event in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title).font(.callout.weight(.medium))
                            Text("\(Fmt.time(event.date)) · \(event.message)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Recent alerts")
            } footer: {
                Text("Each alert repeats at most once every 5 minutes.").font(.caption)
            }
        }
        .formStyle(.grouped)
    }

    private var history: some View {
        Form {
            Section("History") {
                Toggle("Record the last 24 hours", isOn: $historyEnabled)
                LabeledContent("Stored", value: storedDescription)
                HStack {
                    Button("Export History as CSV…") { store.exportHistory() }
                    Button("Clear History", role: .destructive) { store.clearHistory() }
                }
                Text("Saved in ~/Library/Application Support/SysPulse/history.json, one point every 10 seconds.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var storedDescription: String {
        guard let first = store.history.first, let last = store.history.last else { return "Nothing yet" }
        let minutes = Int(last.date.timeIntervalSince(first.date) / 60)
        return "\(store.history.count) points · \(Fmt.duration(minutes: minutes))"
    }
}

/// Reads SMAppService.mainApp.status directly instead of mirroring it in UserDefaults,
/// because the user can also change login items in System Settings.
private struct LaunchAtLoginSection: View {
    @State private var status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    var body: some View {
        Section("Startup") {
            Toggle("Open SysPulse at login", isOn: Binding(
                get: { status == .enabled || status == .requiresApproval },
                set: { setEnabled($0) }
            ))
            if status == .requiresApproval {
                HStack {
                    Text("Allow SysPulse in System Settings to finish turning this on.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Login Items Settings") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
            Text("Works for the app installed in Applications. Turning this on from a build folder registers that copy.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { status = SMAppService.mainApp.status }
    }

    private func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}
