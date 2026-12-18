import SwiftUI

struct NetworkView: View {
    @Environment(MetricsStore.self) private var store
    @State private var window: TimeWindow = .oneMinute
    @State private var sortOrder = [KeyPathComparator(\ProcessNetRow.total, order: .reverse)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card("") {
                    TileRow(tiles: [
                        StatTile(title: "Download", value: Fmt.rate(store.network.inRate), swatch: Palette.blue),
                        StatTile(title: "Upload", value: Fmt.rate(store.network.outRate), swatch: Palette.orange),
                        StatTile(title: "Received", value: Fmt.bytes(store.networkReceivedTotal), detail: "since SysPulse opened"),
                        StatTile(title: "Sent", value: Fmt.bytes(store.networkSentTotal), detail: "since SysPulse opened"),
                    ])
                }

                Card("") {
                    CardHeader("Network Traffic", systemImage: "network") {
                        TimeWindowPicker(window: $window)
                    }
                    TimeSeriesChart(
                        series: [
                            ChartSeries(name: "Download", color: Palette.blue, points: store.liveSeries(window) { $0.netIn }),
                            ChartSeries(name: "Upload", color: Palette.orange, points: store.liveSeries(window) { $0.netOut }),
                        ],
                        minTop: 100_000,
                        xDomain: store.liveDomain(window),
                        height: 200,
                        valueFormat: { Fmt.rate($0) }
                    )
                }

                Card("Interfaces", systemImage: "wifi") {
                    if store.network.interfaces.isEmpty {
                        Text("No active network interfaces.").foregroundStyle(.secondary)
                    }
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                        GridRow {
                            Text("Interface"); Text("Download"); Text("Upload"); Text("Received"); Text("Sent")
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        ForEach(store.network.interfaces) { iface in
                            GridRow {
                                Text(iface.id).font(.callout.monospaced())
                                Text(Fmt.rate(iface.inRate)).monospacedDigit()
                                Text(Fmt.rate(iface.outRate)).monospacedDigit()
                                Text(Fmt.bytes(iface.totalIn)).monospacedDigit()
                                Text(Fmt.bytes(iface.totalOut)).monospacedDigit()
                            }
                        }
                    }
                    Text("en0 is usually Wi-Fi on laptops (Ethernet on desktops); totals count from when SysPulse opened.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Card("Apps Using the Network", systemImage: "app.connected.to.app.below.fill") {
                    if !store.netProcessesAvailable {
                        Text("Per-app network data isn't available (Apple's nettop tool couldn't run).")
                            .foregroundStyle(.secondary)
                    } else if store.netProcesses.isEmpty {
                        Text("Measuring… (updates every 2 seconds)").foregroundStyle(.secondary)
                    } else {
                        Table(store.netProcesses.sorted(using: sortOrder), sortOrder: $sortOrder) {
                            TableColumn("Process", value: \.name) { row in
                                HStack(spacing: 6) {
                                    ProcessIcon(pid: row.id)
                                    Text(row.name)
                                }
                            }
                            TableColumn("PID", value: \.pid) { row in Text(String(row.id)).monospacedDigit() }
                                .width(60)
                            TableColumn("Download", value: \.inRate) { row in Text(Fmt.rate(row.inRate)).monospacedDigit() }
                                .width(100)
                            TableColumn("Upload", value: \.outRate) { row in Text(Fmt.rate(row.outRate)).monospacedDigit() }
                                .width(100)
                        }
                        .frame(height: 280)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("Network")
        .onAppear { store.beginNetworkProcessSampling() }
        .onDisappear { store.endNetworkProcessSampling() }
    }
}
