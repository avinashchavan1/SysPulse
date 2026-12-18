import SwiftUI

struct OverviewView: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                MacInfoCard()
                CPUSummaryCard().frame(minWidth: 220)
                MemorySummaryCard().frame(minWidth: 240)
                QuickStatsCard().frame(minWidth: 220)
            }
            .fixedSize(horizontal: false, vertical: true)

            ProcessTableView()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle("Overview")
    }
}

private struct MacInfoCard: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        let info = store.systemInfo
        let _ = store.lastUpdated // refresh uptime each tick
        Card("This Mac", systemImage: "laptopcomputer") {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                InfoRow(label: "Name", value: info.hostName)
                InfoRow(label: "Model", value: info.marketingName.map { "\($0) (\(info.modelIdentifier))" } ?? info.modelIdentifier)
                InfoRow(label: "Chip", value: info.chip)
                InfoRow(label: "CPU", value: info.coreDescription)
                InfoRow(label: "Threads", value: "\(info.logicalCores) logical CPUs")
                InfoRow(label: "Memory", value: Fmt.bytes(info.totalMemory))
                InfoRow(label: "System", value: info.osVersion)
                InfoRow(label: "Uptime", value: Fmt.uptime(ProcessInfo.processInfo.systemUptime))
            }
        }
        .frame(minWidth: 280)
    }
}

private struct CPUSummaryCard: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        let cpu = store.cpu
        Card("CPU", systemImage: "cpu") {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.percent(cpu.total)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
                Text("in use").foregroundStyle(.secondary)
            }
            SegmentedBar(segments: [
                BarSegment(name: "User", value: cpu.user, color: Palette.blue),
                BarSegment(name: "System", value: cpu.system, color: Palette.orange),
            ], total: 100)
            HStack(spacing: 12) {
                LegendDot(color: Palette.blue, label: "User", value: Fmt.percent(cpu.user))
                LegendDot(color: Palette.orange, label: "System", value: Fmt.percent(cpu.system))
            }
            Text("Idle \(Fmt.percent(cpu.idle)) · \(store.systemInfo.physicalCores) cores")
                .font(.caption).foregroundStyle(.secondary)
            Sparkline(points: store.liveSeries(.oneMinute) { $0.cpuTotal })
                .frame(height: 44)
        }
    }
}

private struct MemorySummaryCard: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        let m = store.memory
        Card("Memory", systemImage: "memorychip") {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.bytes(m.used)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
                Text("of \(Fmt.bytes(m.total))").foregroundStyle(.secondary)
            }
            SegmentedBar(segments: [
                BarSegment(name: "App", value: Double(m.app), color: Palette.slot(0)),
                BarSegment(name: "Wired", value: Double(m.wired), color: Palette.slot(1)),
                BarSegment(name: "Compressed", value: Double(m.compressed), color: Palette.slot(2)),
            ], total: Double(m.total))
            HStack(spacing: 10) {
                LegendDot(color: Palette.slot(0), label: "App")
                LegendDot(color: Palette.slot(1), label: "Wired")
                LegendDot(color: Palette.slot(2), label: "Compressed")
            }
            Text("Available \(Fmt.bytes(m.available)) · Swap \(Fmt.bytes(m.swapUsed))")
                .font(.caption).foregroundStyle(.secondary)
            StatusBadge(text: "Pressure: \(m.pressure.label)", systemImage: m.pressure.symbol, color: m.pressure.color)
        }
    }
}

private struct QuickStatsCard: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        Card("At a Glance", systemImage: "gauge.with.dots.needle.50percent") {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                if let root = store.rootVolume {
                    InfoRow(label: "Disk free", value: "\(Fmt.diskBytes(root.available)) of \(Fmt.diskBytes(root.total))")
                }
                InfoRow(label: "Download", value: Fmt.rate(store.network.inRate))
                InfoRow(label: "Upload", value: Fmt.rate(store.network.outRate))
                InfoRow(label: "Disk read", value: Fmt.rate(store.diskReadRate))
                InfoRow(label: "Disk write", value: Fmt.rate(store.diskWriteRate))
                if store.battery.hasBattery {
                    InfoRow(label: "Battery", value: "\(store.battery.charge)% · \(store.battery.statusText)")
                } else {
                    InfoRow(label: "Power", value: "AC power")
                }
            }
            StatusBadge(
                text: "Thermal: \(store.thermalState.label)",
                systemImage: store.thermalState.symbol,
                color: store.thermalState.color
            )
        }
    }
}
