import SwiftUI

struct DiskView: View {
    @Environment(MetricsStore.self) private var store
    @AppStorage(Prefs.alertDiskThreshold) private var lowThreshold = 10.0
    @State private var window: TimeWindow = .oneMinute

    private var topIO: [ProcessRow] {
        Array(store.processes.filter { $0.detailed && $0.diskTotal > 0 }
            .sorted { $0.diskTotal > $1.diskTotal }
            .prefix(15))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card("Drives", systemImage: "internaldrive") {
                    if store.volumes.isEmpty {
                        Text("Reading drives…").foregroundStyle(.secondary)
                    }
                    ForEach(store.volumes) { volume in
                        volumeRow(volume)
                        if volume.id != store.volumes.last?.id { Divider() }
                    }
                }

                Card("") {
                    CardHeader("Disk Activity", systemImage: "arrow.up.arrow.down") {
                        TimeWindowPicker(window: $window)
                    }
                    TileRow(tiles: [
                        StatTile(title: "Reading", value: Fmt.rate(store.diskReadRate), swatch: Palette.blue),
                        StatTile(title: "Writing", value: Fmt.rate(store.diskWriteRate), swatch: Palette.orange),
                    ])
                    TimeSeriesChart(
                        series: [
                            ChartSeries(name: "Read", color: Palette.blue, points: store.liveSeries(window) { $0.diskRead }),
                            ChartSeries(name: "Write", color: Palette.orange, points: store.liveSeries(window) { $0.diskWrite }),
                        ],
                        minTop: 1_000_000,
                        xDomain: store.liveDomain(window),
                        height: 200,
                        valueFormat: { Fmt.rate($0) }
                    )
                }

                Card("Processes Using the Disk", systemImage: "list.bullet") {
                    if topIO.isEmpty {
                        Text("No disk activity from your processes right now.")
                            .foregroundStyle(.secondary)
                    } else {
                        Table(topIO) {
                            TableColumn("Process") { row in
                                HStack(spacing: 6) {
                                    ProcessIcon(pid: row.id)
                                    Text(row.name)
                                }
                            }
                            TableColumn("PID") { row in Text(String(row.id)).monospacedDigit() }
                                .width(60)
                            TableColumn("Read") { row in Text(Fmt.rate(row.diskRead)).monospacedDigit() }
                                .width(90)
                            TableColumn("Write") { row in Text(Fmt.rate(row.diskWrite)).monospacedDigit() }
                                .width(90)
                        }
                        .frame(height: 260)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("Disk")
    }

    @ViewBuilder
    private func volumeRow(_ volume: VolumeInfo) -> some View {
        let low = volume.freePercent < lowThreshold
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: volume.isInternal ? "internaldrive.fill" : "externaldrive.fill")
                    .foregroundStyle(.secondary)
                Text(volume.name).font(.callout.weight(.semibold))
                Text(volume.format).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if low {
                    StatusBadge(text: "Low space", systemImage: "exclamationmark.triangle.fill", color: Palette.warning)
                }
                Text("\(Fmt.diskBytes(volume.available)) free of \(Fmt.diskBytes(volume.total))")
                    .monospacedDigit()
            }
            SegmentedBar(
                segments: [BarSegment(name: "Used", value: Double(volume.used), color: Palette.blue)],
                total: Double(volume.total),
                height: 12
            )
            Text("\(Fmt.diskBytes(volume.used)) used (\(Fmt.percent(volume.usedFraction * 100)))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
