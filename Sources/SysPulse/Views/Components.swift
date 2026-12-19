import SwiftUI
import Charts

struct Card<Content: View>: View {
    var title: String
    var systemImage: String?
    var content: Content
    @AppStorage(Prefs.compactMode) private var compact = false

    init(_ title: String, systemImage: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if !title.isEmpty {
                if let systemImage {
                    Label(title, systemImage: systemImage).font(.headline)
                } else {
                    Text(title).font(.headline)
                }
            }
            content
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        )
    }
}

struct StatTile: View {
    var title: String
    var value: String
    var detail: String? = nil
    var swatch: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                if let swatch {
                    RoundedRectangle(cornerRadius: 2).fill(swatch).frame(width: 8, height: 8)
                }
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Row of tiles separated by hairlines.
struct TileRow: View {
    var tiles: [StatTile]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                if index > 0 { Divider() }
                tile
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct BarSegment: Identifiable {
    var id: String { name }
    var name: String
    var value: Double
    var color: Color
}

/// Horizontal stacked bar with a 2 pt gap between segments.
struct SegmentedBar: View {
    var segments: [BarSegment]
    var total: Double
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let visible = segments.filter { $0.value > 0 }
            let gaps = CGFloat(max(0, visible.count - 1)) * 2
            let usable = max(0, geo.size.width - gaps)
            HStack(spacing: 2) {
                ForEach(visible) { segment in
                    RoundedRectangle(cornerRadius: min(4, height / 2))
                        .fill(segment.color)
                        .frame(width: total > 0 ? usable * min(1, segment.value / total) : 0)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: min(4, height / 2)).fill(Palette.track))
    }
}

struct LegendDot: View {
    var color: Color
    var label: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(label).foregroundStyle(.secondary)
            if let value { Text(value).monospacedDigit() }
        }
        .font(.caption)
    }
}

/// Status is always icon + label + color, never color alone.
struct StatusBadge: View {
    var text: String
    var systemImage: String
    var color: Color

    var body: some View {
        Label {
            Text(text).foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(color)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.15)))
    }
}

struct InfoRow: View {
    var label: String
    var value: String

    var body: some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.leading)
            Text(value).textSelection(.enabled).lineLimit(1).truncationMode(.middle).help(value)
        }
        .font(.callout)
    }
}

struct RingGauge: View {
    var fraction: Double
    var color: Color
    var label: String
    var sublabel: String
    var size: CGFloat = 140

    var body: some View {
        ZStack {
            Circle().stroke(Palette.track, lineWidth: 12)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(label).font(.system(size: size * 0.2, weight: .semibold)).monospacedDigit()
                Text(sublabel).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .padding(6)
    }
}

struct Sparkline: View {
    var points: [TimedValue]
    var color: Color = Palette.blue
    var maxValue: Double = 100

    var body: some View {
        Chart(points) { p in
            AreaMark(x: .value("Time", p.date), y: .value("Value", p.value))
                .foregroundStyle(color.opacity(0.2))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Time", p.date), y: .value("Value", p.value))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
        }
        .chartYScale(domain: 0...maxValue)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }
}

struct ProcessIcon: View {
    // Not @Environment: Table cells (NSTableView-backed) don't inherit the
    // Observable environment on recent macOS, which crashed at launch.
    private var store: MetricsStore { MetricsStore.shared }
    var pid: Int32

    var body: some View {
        if let icon = store.appIcons[pid] {
            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
        } else {
            Image(systemName: "gearshape")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
        }
    }
}

struct TimeWindowPicker: View {
    @Binding var window: TimeWindow

    var body: some View {
        Picker("Time window", selection: $window) {
            ForEach(TimeWindow.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

/// Card header with a title on the left and controls on the right.
struct CardHeader<Accessory: View>: View {
    var title: String
    var systemImage: String
    var accessory: Accessory

    init(_ title: String, systemImage: String, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.systemImage = systemImage
        self.accessory = accessory()
    }

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage).font(.headline)
            Spacer()
            accessory
        }
    }
}
