import SwiftUI
import Charts

struct MemoryView: View {
    @Environment(MetricsStore.self) private var store
    @State private var window: TimeWindow = .fiveMinutes

    private struct Slice: Identifiable {
        var id: String { name }
        var name: String
        var bytes: UInt64
        var color: Color
        var detail: String
    }

    private var slices: [Slice] {
        let m = store.memory
        return [
            Slice(name: "App Memory", bytes: m.app, color: Palette.slot(0), detail: "Used by apps and processes"),
            Slice(name: "Wired", bytes: m.wired, color: Palette.slot(1), detail: "Kept by macOS; can't be freed"),
            Slice(name: "Compressed", bytes: m.compressed, color: Palette.slot(2), detail: "Squeezed to save space"),
            Slice(name: "Cached Files", bytes: m.cached, color: Palette.slot(3), detail: "Freed automatically when needed"),
            Slice(name: "Free", bytes: m.free, color: Palette.neutral, detail: "Not in use"),
        ]
    }

    var body: some View {
        let m = store.memory
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card("") {
                    TileRow(tiles: [
                        StatTile(title: "Installed", value: Fmt.bytes(m.total)),
                        StatTile(title: "Used", value: Fmt.bytes(m.used), detail: Fmt.percent(m.usedFraction * 100)),
                        StatTile(title: "Available", value: Fmt.bytes(m.available), detail: "incl. cached files"),
                        StatTile(title: "Swap Used", value: Fmt.bytes(m.swapUsed), detail: "of \(Fmt.bytes(m.swapTotal))"),
                    ])
                    StatusBadge(text: "Memory pressure: \(m.pressure.label)", systemImage: m.pressure.symbol, color: m.pressure.color)
                }

                Card("Where Your Memory Goes", systemImage: "chart.pie") {
                    HStack(alignment: .center, spacing: 28) {
                        donut.frame(width: 220, height: 220)
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(slices) { slice in
                                HStack(alignment: .top, spacing: 8) {
                                    RoundedRectangle(cornerRadius: 3).fill(slice.color).frame(width: 12, height: 12).padding(.top, 3)
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack {
                                            Text(slice.name).font(.callout.weight(.medium))
                                            Spacer()
                                            Text(Fmt.bytes(slice.bytes)).monospacedDigit()
                                            Text(m.total > 0 ? Fmt.percent(Double(slice.bytes) / Double(m.total) * 100) : "—")
                                                .monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                                        }
                                        Text(slice.detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: 420)
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    Card("") {
                        CardHeader("Memory Pressure", systemImage: "gauge.with.dots.needle.67percent") {
                            TimeWindowPicker(window: $window)
                        }
                        TimeSeriesChart(
                            series: [ChartSeries(name: "Pressure", color: Palette.blue, points: store.liveSeries(window) { $0.pressure })],
                            yMax: 100,
                            xDomain: store.liveDomain(window),
                            height: 170,
                            valueFormat: { Fmt.percent($0) }
                        )
                    }
                    Card("Swap Used", systemImage: "arrow.left.arrow.right") {
                        TimeSeriesChart(
                            series: [ChartSeries(name: "Swap", color: Palette.blue, points: store.liveSeries(window) { Double($0.swapUsed) })],
                            minTop: 1_073_741_824,
                            xDomain: store.liveDomain(window),
                            height: 170,
                            valueFormat: { Fmt.bytes(UInt64(max(0, $0))) }
                        )
                    }
                }

                Card("Top 10 Processes by Memory", systemImage: "chart.bar.xaxis") {
                    TopMemoryChart(rows: Array(store.processes.sorted { $0.memory > $1.memory }.prefix(10)))
                }
            }
            .padding(16)
        }
        .navigationTitle("Memory")
    }

    private var donut: some View {
        let m = store.memory
        return Chart(slices) { slice in
            SectorMark(
                angle: .value("Bytes", Double(slice.bytes)),
                innerRadius: .ratio(0.62),
                angularInset: 1.5
            )
            .cornerRadius(4)
            .foregroundStyle(by: .value("Type", slice.name))
        }
        .chartForegroundStyleScale(domain: slices.map(\.name), range: slices.map(\.color))
        .chartLegend(.hidden)
        .chartBackground { proxy in
            GeometryReader { geo in
                if let anchor = proxy.plotFrame {
                    let frame = geo[anchor]
                    VStack(spacing: 2) {
                        Text(Fmt.bytes(m.used)).font(.title2.weight(.semibold)).monospacedDigit()
                        Text("used of \(Fmt.bytes(m.total))").font(.caption).foregroundStyle(.secondary)
                    }
                    .position(x: frame.midX, y: frame.midY)
                }
            }
        }
    }
}

struct TopMemoryChart: View {
    var rows: [ProcessRow]

    var body: some View {
        Chart(Self.labeled(rows)) { item in
            BarMark(
                x: .value("Memory", Double(item.bytes)),
                y: .value("Process", item.label)
            )
            .foregroundStyle(Palette.blue)
            .cornerRadius(4)
            .annotation(position: .trailing, spacing: 6) {
                Text(Fmt.bytes(item.bytes)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks { _ in AxisValueLabel() }
        }
        .frame(height: CGFloat(max(rows.count, 1)) * 26 + 10)
    }

    struct Item: Identifiable {
        var id: Int32
        var label: String
        var bytes: UInt64
    }

    /// Adds the PID when two processes share a name, so bars don't merge.
    static func labeled(_ rows: [ProcessRow]) -> [Item] {
        var counts: [String: Int] = [:]
        for r in rows { counts[r.name, default: 0] += 1 }
        return rows.map {
            Item(id: $0.id, label: counts[$0.name, default: 0] > 1 ? "\($0.name) (\($0.id))" : $0.name, bytes: $0.memory)
        }
    }
}
