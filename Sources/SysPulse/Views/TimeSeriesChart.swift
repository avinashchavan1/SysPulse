import SwiftUI
import Charts

struct ChartSeries: Identifiable {
    var id: String { name }
    var name: String
    var color: Color
    var points: [TimedValue]
}

/// Line or stacked-area chart over time, with a hover crosshair and tooltip.
struct TimeSeriesChart: View {
    var series: [ChartSeries]
    var stacked: Bool
    var yMax: Double?
    var minTop: Double
    var xDomain: ClosedRange<Date>?
    var timeFormat: Date.FormatStyle
    var valueFormat: (Double) -> String
    var height: CGFloat
    var onSelect: ((Date?) -> Void)?

    @State private var selected: Date?
    @AppStorage(Prefs.compactMode) private var compact = false

    init(
        series: [ChartSeries],
        stacked: Bool = false,
        yMax: Double? = nil,
        minTop: Double = 1,
        xDomain: ClosedRange<Date>? = nil,
        timeFormat: Date.FormatStyle = .dateTime.hour().minute().second(),
        height: CGFloat = 200,
        valueFormat: @escaping (Double) -> String = { String(format: "%.0f", $0) },
        onSelect: ((Date?) -> Void)? = nil
    ) {
        self.series = series
        self.stacked = stacked
        self.yMax = yMax
        self.minTop = minTop
        self.xDomain = xDomain
        self.timeFormat = timeFormat
        self.valueFormat = valueFormat
        self.height = height
        self.onSelect = onSelect
    }

    private var top: Double {
        if let yMax { return yMax }
        var maxValue = 0.0
        if stacked {
            var sums: [Date: Double] = [:]
            for s in series { for p in s.points { sums[p.date, default: 0] += p.value } }
            maxValue = sums.values.max() ?? 0
        } else {
            maxValue = series.flatMap(\.points).map(\.value).max() ?? 0
        }
        return max(minTop, maxValue * 1.15)
    }

    private var domain: ClosedRange<Date> {
        if let xDomain { return xDomain }
        let dates = series.flatMap(\.points).map(\.date)
        guard let lo = dates.min(), let hi = dates.max(), lo < hi else {
            let now = Date()
            return now.addingTimeInterval(-60)...now
        }
        return lo...hi
    }

    /// ~5 round tick times, keeping labels away from the plot's edges where
    /// Swift Charts clips them ("1", "…").
    private var xTicks: [Date] {
        let d = domain
        let span = d.upperBound.timeIntervalSince(d.lowerBound)
        guard span > 0 else { return [] }
        let steps: [TimeInterval] = [5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 21600, 43200]
        let step = steps.first { span / $0 <= 5 } ?? 86400
        let margin = span * 0.07
        var t = (d.lowerBound.timeIntervalSinceReferenceDate / step).rounded(.up) * step
        var ticks: [Date] = []
        while t <= d.upperBound.timeIntervalSinceReferenceDate {
            let date = Date(timeIntervalSinceReferenceDate: t)
            if date.timeIntervalSince(d.lowerBound) >= margin, d.upperBound.timeIntervalSince(date) >= margin {
                ticks.append(date)
            }
            t += step
        }
        return ticks
    }

    var body: some View {
        Chart {
            ForEach(series) { s in
                ForEach(s.points) { p in
                    if stacked {
                        AreaMark(
                            x: .value("Time", p.date),
                            y: .value("Value", p.value),
                            stacking: .standard
                        )
                        .foregroundStyle(by: .value("Series", s.name))
                        .interpolationMethod(.monotone)
                    } else {
                        LineMark(
                            x: .value("Time", p.date),
                            y: .value("Value", p.value),
                            series: .value("Series", s.name)
                        )
                        .foregroundStyle(by: .value("Series", s.name))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                    }
                }
            }
            if let selected, let tip = tooltip(at: selected) {
                RuleMark(x: .value("Selected", tip.date))
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(
                        position: .top,
                        spacing: 4,
                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                    ) {
                        ChartTooltip(title: tip.date.formatted(timeFormat), rows: tip.rows)
                    }
            }
        }
        .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
        .chartLegend(series.count > 1 ? .visible : .hidden)
        .chartLegend(position: .top, alignment: .leading)
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...top)
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: xTicks) { _ in
                AxisGridLine().foregroundStyle(Palette.grid)
                AxisValueLabel(format: timeFormat)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Palette.grid)
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(valueFormat(v)) }
                }
            }
        }
        .frame(height: compact ? height * 0.75 : height)
        .padding(.top, 4)
        .onChange(of: selected) { onSelect?(selected) }
    }

    private func tooltip(at date: Date) -> (date: Date, rows: [ChartTooltip.Row])? {
        let all = series.flatMap(\.points)
        guard let nearest = all.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }) else { return nil }
        let rows = series.compactMap { s -> ChartTooltip.Row? in
            guard let p = s.points.min(by: {
                abs($0.date.timeIntervalSince(nearest.date)) < abs($1.date.timeIntervalSince(nearest.date))
            }) else { return nil }
            return ChartTooltip.Row(name: s.name, color: s.color, value: valueFormat(p.value))
        }
        return (nearest.date, rows)
    }
}

struct ChartTooltip: View {
    struct Row: Identifiable {
        var id: String { name }
        var name: String
        var color: Color
        var value: String
    }

    var title: String
    var rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold))
            ForEach(rows) { row in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(row.color).frame(width: 8, height: 8)
                    Text(row.name).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(row.value).monospacedDigit()
                }
                .font(.caption)
            }
        }
        .padding(8)
        .frame(minWidth: 140)
        .background(RoundedRectangle(cornerRadius: 8).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
    }
}
