import SwiftUI

struct HistoryView: View {
    @Environment(MetricsStore.self) private var store
    @State private var range: HistoryRange = .oneHour
    @State private var selectedDate: Date?

    private var points: [HistoryPoint] {
        let start = Date().addingTimeInterval(-Double(range.rawValue))
        return HistoryStore.downsample(store.history.filter { $0.date >= start }, maxCount: 360)
    }

    var body: some View {
        let pts = points
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Picker("Range", selection: $range) {
                        ForEach(HistoryRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    Text("Hover a chart to see what was running at that moment.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        store.exportHistory()
                    } label: {
                        Label("Export CSV", systemImage: "square.and.arrow.up")
                    }
                }

                if pts.count < 2 {
                    Card("") {
                        ContentUnavailableView(
                            "Collecting history…",
                            systemImage: "clock.arrow.circlepath",
                            description: Text("SysPulse saves a data point every 10 seconds and keeps 24 hours. Check back in a minute.")
                        )
                        .frame(height: 260)
                    }
                } else {
                    if let selected = nearest(to: selectedDate, in: pts) {
                        detail(for: selected)
                    }
                    chartCard("CPU", icon: "cpu", series: [
                        ChartSeries(name: "CPU", color: Palette.blue, points: pts.map { TimedValue(date: $0.date, value: $0.cpu) }),
                    ], yMax: 100, format: { Fmt.percent($0) })
                    chartCard("Memory Used", icon: "memorychip", series: [
                        ChartSeries(name: "Memory", color: Palette.blue, points: pts.map { TimedValue(date: $0.date, value: $0.memory) }),
                    ], yMax: 100, format: { Fmt.percent($0) })
                    chartCard("Network", icon: "network", series: [
                        ChartSeries(name: "Download", color: Palette.blue, points: pts.map { TimedValue(date: $0.date, value: $0.netIn) }),
                        ChartSeries(name: "Upload", color: Palette.orange, points: pts.map { TimedValue(date: $0.date, value: $0.netOut) }),
                    ], yMax: nil, minTop: 100_000, format: { Fmt.rate($0) })
                    chartCard("Disk", icon: "internaldrive", series: [
                        ChartSeries(name: "Read", color: Palette.blue, points: pts.map { TimedValue(date: $0.date, value: $0.diskRead) }),
                        ChartSeries(name: "Write", color: Palette.orange, points: pts.map { TimedValue(date: $0.date, value: $0.diskWrite) }),
                    ], yMax: nil, minTop: 1_000_000, format: { Fmt.rate($0) })
                }
            }
            .padding(16)
        }
        .navigationTitle("History")
    }

    private func chartCard(
        _ title: String,
        icon: String,
        series: [ChartSeries],
        yMax: Double?,
        minTop: Double = 1,
        format: @escaping (Double) -> String
    ) -> some View {
        Card(title, systemImage: icon) {
            TimeSeriesChart(
                series: series,
                yMax: yMax,
                minTop: minTop,
                xDomain: Date().addingTimeInterval(-Double(range.rawValue))...Date(),
                timeFormat: .dateTime.hour().minute(),
                height: 170,
                valueFormat: format,
                onSelect: { date in
                    if let date { selectedDate = date }
                }
            )
        }
    }

    private func nearest(to date: Date?, in pts: [HistoryPoint]) -> HistoryPoint? {
        guard let date else { return nil }
        return pts.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    private func detail(for p: HistoryPoint) -> some View {
        Card("At \(p.date.formatted(date: .abbreviated, time: .shortened))", systemImage: "scope") {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CPU \(Fmt.percent(p.cpu)) · Memory \(Fmt.percent(p.memory))").font(.callout.weight(.medium))
                    Text("↓ \(Fmt.rate(p.netIn))  ↑ \(Fmt.rate(p.netOut))  Disk R \(Fmt.rate(p.diskRead)) W \(Fmt.rate(p.diskWrite))")
                        .font(.caption).foregroundStyle(.secondary)
                    if let battery = p.battery {
                        Text("Battery \(Fmt.percent(battery))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top CPU").font(.caption.weight(.semibold))
                    ForEach(p.topCPU, id: \.self) { Text($0).font(.caption) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top Memory").font(.caption.weight(.semibold))
                    ForEach(p.topMemory, id: \.self) { Text($0).font(.caption) }
                }
                Spacer()
                Button("Clear") { selectedDate = nil }
            }
        }
    }
}
