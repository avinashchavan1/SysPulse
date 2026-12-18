import SwiftUI

struct MenuBarLabel: View {
    var store: MetricsStore
    @AppStorage(Prefs.menuBarShowCPU) private var showCPU = true
    @AppStorage(Prefs.menuBarShowRAM) private var showRAM = true
    @AppStorage(Prefs.menuBarShowNetwork) private var showNetwork = false

    var body: some View {
        let parts = labelParts
        if parts.isEmpty {
            Image(systemName: "speedometer")
        } else {
            Text(parts.joined(separator: "  ")).monospacedDigit()
        }
    }

    private var labelParts: [String] {
        var parts: [String] = []
        if showCPU { parts.append("CPU \(Fmt.percent(store.cpu.total))") }
        if showRAM { parts.append("RAM \(Fmt.percent(store.memory.usedFraction * 100))") }
        if showNetwork { parts.append("↓\(Fmt.rate(store.network.inRate))") }
        return parts
    }
}

struct MenuBarView: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let m = store.memory
        let top = Array(store.processes.sorted { $0.cpu > $1.cpu }.prefix(5))
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SysPulse").font(.headline)
                Spacer()
                StatusBadge(text: store.thermalState.label, systemImage: store.thermalState.symbol, color: store.thermalState.color)
            }

            meter(title: "CPU", value: Fmt.percent(store.cpu.total), fraction: store.cpu.total / 100)
            Sparkline(points: store.liveSeries(.oneMinute) { $0.cpuTotal }).frame(height: 36)

            meter(title: "Memory", value: "\(Fmt.bytes(m.used)) of \(Fmt.bytes(m.total))", fraction: m.usedFraction)
            HStack {
                StatusBadge(text: "Pressure: \(m.pressure.label)", systemImage: m.pressure.symbol, color: m.pressure.color)
                Spacer()
                Text("Swap \(Fmt.bytes(m.swapUsed))").font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                Label(Fmt.rate(store.network.inRate), systemImage: "arrow.down")
                Label(Fmt.rate(store.network.outRate), systemImage: "arrow.up")
                Spacer()
                if store.battery.hasBattery {
                    Label("\(store.battery.charge)%", systemImage: store.battery.isCharging ? "battery.100.bolt" : "battery.75")
                }
            }
            .font(.caption)
            .monospacedDigit()

            Divider()
            Text("Top processes").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(top) { row in
                HStack(spacing: 6) {
                    ProcessIcon(pid: row.id)
                    Text(row.name).lineLimit(1)
                    Spacer()
                    Text(Fmt.percent(row.cpu, digits: 1)).monospacedDigit().foregroundStyle(.secondary)
                    Menu {
                        Button("Quit") { ProcessActions.confirmAndTerminate(name: row.name, pid: row.id, force: false) }
                        Button("Force Quit") { ProcessActions.confirmAndTerminate(name: row.name, pid: row.id, force: true) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .font(.callout)
            }

            Divider()
            HStack {
                Button("Open SysPulse") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                SettingsLink { Text("Settings…") }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func meter(title: String, value: String, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.callout.weight(.medium))
                Spacer()
                Text(value).monospacedDigit().font(.callout)
            }
            SegmentedBar(segments: [BarSegment(name: title, value: fraction, color: Palette.blue)], total: 1, height: 8)
        }
    }
}
