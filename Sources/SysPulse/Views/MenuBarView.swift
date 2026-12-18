import SwiftUI

/// The status item at the top of the screen: SF Symbol icons with live
/// values. MenuBarExtra labels only render one image and one text, so the
/// strip is drawn into a template image (the menu bar tints it for light
/// and dark, like Apple's own items).
struct MenuBarLabel: View {
    var store: MetricsStore
    @Environment(\.openWindow) private var openWindow
    @AppStorage(Prefs.menuBarShowCPU) private var showCPU = true
    @AppStorage(Prefs.menuBarShowRAM) private var showRAM = true
    @AppStorage(Prefs.menuBarShowNetwork) private var showNetwork = true
    @AppStorage(Prefs.menuBarShowDisk) private var showDisk = false
    @AppStorage(Prefs.menuBarShowBattery) private var showBattery = false
    @AppStorage(Prefs.menuBarShowThermal) private var showThermal = true

    var body: some View {
        let items = currentItems
        Group {
            if items.isEmpty {
                Image(systemName: "gauge.with.dots.needle.50percent")
            } else if let image = MenuBarImageCache.image(for: items) {
                Image(nsImage: image)
            } else {
                Text(items.map(\.accessibilityText).joined(separator: "  "))
            }
        }
        .accessibilityLabel(items.map(\.accessibilityText).joined(separator: ", "))
        .onAppear { AppDelegate.openMainWindow = { openWindow(id: "main") } }
    }

    private var currentItems: [MenuBarItem] {
        var items: [MenuBarItem] = []
        if showCPU {
            items.append(.single(icon: "cpu", value: Fmt.percent(store.cpu.total), width: 30, label: "CPU"))
        }
        if showRAM {
            items.append(.single(icon: "memorychip", value: Fmt.percent(store.memory.usedFraction * 100), width: 30, label: "Memory"))
        }
        if showNetwork {
            items.append(.stacked(icon: "network", top: "↑ " + Fmt.shortRate(store.network.outRate),
                                  bottom: "↓ " + Fmt.shortRate(store.network.inRate), label: "Network"))
        }
        if showDisk {
            items.append(.stacked(icon: "internaldrive", top: "R " + Fmt.shortRate(store.diskReadRate),
                                  bottom: "W " + Fmt.shortRate(store.diskWriteRate), label: "Disk"))
        }
        if showBattery, store.battery.hasBattery {
            let b = store.battery
            let icon = b.isCharging ? "battery.100percent.bolt" : MenuBarItem.batteryIcon(b.charge)
            items.append(.single(icon: icon, value: "\(b.charge)%", width: 30, label: "Battery"))
        }
        if showThermal, store.thermalState != .nominal {
            items.append(.single(icon: "thermometer.high", value: store.thermalState.label, width: 0, label: "Thermal"))
        }
        return items
    }
}

enum MenuBarItem: Hashable {
    case single(icon: String, value: String, width: CGFloat, label: String)
    case stacked(icon: String, top: String, bottom: String, label: String)

    var accessibilityText: String {
        switch self {
        case let .single(_, value, _, label): return "\(label) \(value)"
        case let .stacked(_, top, bottom, label): return "\(label) \(top) \(bottom)"
        }
    }

    static func batteryIcon(_ charge: Int) -> String {
        switch charge {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

private struct MenuBarStrip: View {
    var items: [MenuBarItem]

    var body: some View {
        HStack(spacing: 9) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                switch item {
                case let .single(icon, value, width, _):
                    HStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: 12, weight: .medium))
                        Text(value)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .frame(minWidth: width, alignment: .trailing)
                    }
                case let .stacked(icon, top, bottom, _):
                    HStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: 12, weight: .medium))
                        VStack(alignment: .trailing, spacing: -1) {
                            Text(top)
                            Text(bottom)
                        }
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .frame(minWidth: 44, alignment: .trailing)
                    }
                }
            }
        }
        .padding(.horizontal, 2)
        .foregroundStyle(.black)
        .frame(height: 22)
        .fixedSize()
    }
}

/// Re-renders only when the visible text changes, so an idle machine
/// costs almost nothing.
@MainActor
enum MenuBarImageCache {
    private static var lastItems: [MenuBarItem] = []
    private static var lastImage: NSImage?

    static func image(for items: [MenuBarItem]) -> NSImage? {
        if items == lastItems, let lastImage { return lastImage }
        let renderer = ImageRenderer(content: MenuBarStrip(items: items))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = true
        lastItems = items
        lastImage = image
        return image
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
        .background(WindowVisibilityReporter { store.setMenuPanelVisible($0) })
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
