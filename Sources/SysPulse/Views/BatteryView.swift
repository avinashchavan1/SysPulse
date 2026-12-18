import SwiftUI

struct BatteryView: View {
    @Environment(MetricsStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.battery.hasBattery {
                    batteryCards
                } else {
                    Card("Power", systemImage: "powerplug") {
                        Text("This Mac has no battery. It runs on AC power.")
                            .foregroundStyle(.secondary)
                    }
                }
                thermalCard
            }
            .padding(16)
        }
        .navigationTitle("Battery & Thermal")
    }

    @ViewBuilder
    private var batteryCards: some View {
        let b = store.battery
        let low = b.charge <= 20 && !b.isPluggedIn
        Card("Battery", systemImage: b.isCharging ? "battery.100.bolt" : "battery.75") {
            HStack(alignment: .center, spacing: 28) {
                RingGauge(
                    fraction: Double(b.charge) / 100,
                    color: low ? Palette.critical : Palette.good,
                    label: "\(b.charge)%",
                    sublabel: b.statusText
                )
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                    InfoRow(label: "Status", value: b.statusText)
                    if let minutes = b.minutesRemaining {
                        InfoRow(label: b.isCharging ? "Until full" : "Time left", value: Fmt.duration(minutes: minutes))
                    }
                    if let health = b.healthPercent {
                        InfoRow(label: "Health", value: "\(Fmt.percent(health)) of original capacity")
                    }
                    if let condition = b.condition {
                        InfoRow(label: "Condition", value: condition)
                    }
                    if let cycles = b.cycleCount {
                        InfoRow(label: "Charge cycles", value: "\(cycles)")
                    }
                    if let design = b.designCapacity, let full = b.fullChargeCapacity {
                        InfoRow(label: "Capacity", value: "\(full) mAh now · \(design) mAh when new")
                    }
                    if let temp = b.temperature {
                        InfoRow(label: "Temperature", value: String(format: "%.1f °C", temp))
                    }
                    if let volts = b.voltage {
                        InfoRow(label: "Voltage", value: String(format: "%.2f V", volts))
                    }
                    if let input = b.systemPowerIn, b.isPluggedIn {
                        InfoRow(label: "Mac power use", value: String(format: "%.1f W from the adapter", input))
                    }
                    if let watts = b.watts, watts > 0.05 {
                        InfoRow(label: b.isCharging ? "Charging power" : "Power draw", value: String(format: "%.1f W", watts))
                    }
                }
            }
            if low {
                StatusBadge(text: "Low battery", systemImage: "battery.25", color: Palette.critical)
            }
        }

        let points = store.history
            .compactMap { p in p.battery.map { TimedValue(date: p.date, value: $0) } }
        Card("Charge over the Last 24 Hours", systemImage: "chart.xyaxis.line") {
            if points.count < 2 {
                Text("SysPulse records battery charge every 10 seconds. The chart appears after a few minutes.")
                    .foregroundStyle(.secondary)
            } else {
                TimeSeriesChart(
                    series: [ChartSeries(name: "Charge", color: Palette.blue, points: Self.thin(points, to: 400))],
                    yMax: 100,
                    timeFormat: .dateTime.hour().minute(),
                    height: 180,
                    valueFormat: { Fmt.percent($0) }
                )
            }
        }
    }

    private var thermalCard: some View {
        Card("Thermal State", systemImage: "thermometer.medium") {
            StatusBadge(
                text: store.thermalState.label,
                systemImage: store.thermalState.symbol,
                color: store.thermalState.color
            )
            Text(store.thermalState.explanation)
            Text("macOS doesn't let regular apps read CPU temperature sensors, so SysPulse shows the system's own thermal state. A Serious or Critical state means your Mac is slowing down to cool off.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    static func thin(_ points: [TimedValue], to maxCount: Int) -> [TimedValue] {
        guard points.count > maxCount else { return points }
        let step = Int((Double(points.count) / Double(maxCount)).rounded(.up))
        return stride(from: 0, to: points.count, by: step).map { points[$0] }
    }
}
