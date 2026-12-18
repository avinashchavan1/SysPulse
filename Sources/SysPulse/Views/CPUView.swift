import SwiftUI

struct CPUView: View {
    @Environment(MetricsStore.self) private var store
    @State private var window: TimeWindow = .oneMinute

    var body: some View {
        let cpu = store.cpu
        let info = store.systemInfo
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card("") {
                    TileRow(tiles: [
                        StatTile(title: "Total", value: Fmt.percent(cpu.total)),
                        StatTile(title: "User", value: Fmt.percent(cpu.user), swatch: Palette.blue),
                        StatTile(title: "System", value: Fmt.percent(cpu.system), swatch: Palette.orange),
                        StatTile(title: "Idle", value: Fmt.percent(cpu.idle)),
                        StatTile(title: "Cores", value: "\(info.physicalCores)", detail: info.efficiencyCores > 0
                                 ? "\(info.performanceCores)P + \(info.efficiencyCores)E" : "\(info.logicalCores) threads"),
                        StatTile(title: "Thermal", value: store.thermalState.label),
                    ])
                }

                Card("") {
                    CardHeader("CPU Usage", systemImage: "chart.xyaxis.line") {
                        TimeWindowPicker(window: $window)
                    }
                    TimeSeriesChart(
                        series: [
                            ChartSeries(name: "User", color: Palette.blue, points: store.liveSeries(window) { $0.cpuUser }),
                            ChartSeries(name: "System", color: Palette.orange, points: store.liveSeries(window) { $0.cpuSystem }),
                        ],
                        stacked: true,
                        yMax: 100,
                        xDomain: store.liveDomain(window),
                        height: 220,
                        valueFormat: { Fmt.percent($0) }
                    )
                }

                Card("Usage per Core", systemImage: "square.grid.3x3.fill") {
                    CoreGrid(values: cpu.perCore, efficiencyCount: info.efficiencyCores)
                    if info.efficiencyCores > 0 {
                        Text("E = Efficiency cores (light, background work) · P = Performance cores (heavy work)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Card("") {
                    CardHeader("Top Processes over Time", systemImage: "list.number") {
                        TimeWindowPicker(window: $window)
                    }
                    if store.processSeries.isEmpty {
                        Text("Collecting data…").foregroundStyle(.secondary).frame(height: 200)
                    } else {
                        TimeSeriesChart(
                            series: store.processSeries.map {
                                ChartSeries(name: $0.label, color: Palette.slot($0.slot), points: store.trail(for: $0, window: window))
                            },
                            minTop: 10,
                            xDomain: store.liveDomain(window),
                            height: 220,
                            valueFormat: { Fmt.percent($0) }
                        )
                        Text("100% = one full core. A process can go above 100% when it uses several cores.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("CPU")
    }
}

struct CoreGrid: View {
    var values: [Double]
    var efficiencyCount: Int

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 10) {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                VStack(spacing: 4) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4).fill(Palette.track)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Palette.blue)
                            .frame(height: max(2, 64 * min(100, value) / 100))
                    }
                    .frame(height: 64)
                    Text(Fmt.percent(value)).font(.caption2).monospacedDigit()
                    Text(label(index)).font(.caption2).foregroundStyle(.secondary)
                }
                .help("\(label(index)): \(Fmt.percent(value))")
            }
        }
    }

    private func label(_ index: Int) -> String {
        guard efficiencyCount > 0 else { return "CPU \(index + 1)" }
        return index < efficiencyCount ? "E\(index + 1)" : "P\(index - efficiencyCount + 1)"
    }
}
