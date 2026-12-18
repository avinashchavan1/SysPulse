import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    /// A color with separately tuned light and dark steps.
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

/// Chart colors. Categorical slots are used in this fixed order
/// (validated for color-blind separation); status colors are reserved
/// for state and always shown with an icon + label.
enum Palette {
    static let series: [Color] = [
        .dynamic(light: 0x257de0, dark: 0x338ced), // 1 blue
        .dynamic(light: 0xf47230, dark: 0xe76624), // 2 orange
        .dynamic(light: 0x00b894, dark: 0x00a888), // 3 aqua
        .dynamic(light: 0xf2a600, dark: 0xd28e05), // 4 yellow
        .dynamic(light: 0xee7fac, dark: 0xe24d8b), // 5 magenta
        .dynamic(light: 0x008a17, dark: 0x0aac23), // 6 green
        .dynamic(light: 0x6a4ce2, dark: 0x9887ef), // 7 violet
        .dynamic(light: 0xec4647, dark: 0xeb6263), // 8 red
    ]

    static func slot(_ index: Int) -> Color { series[max(0, index) % series.count] }

    static var blue: Color { series[0] }
    static var orange: Color { series[1] }
    static var aqua: Color { series[2] }
    static var yellow: Color { series[3] }

    static let neutral = Color.dynamic(light: 0xc2c2c2, dark: 0x5a5a5a)
    static let track = Color.dynamic(light: 0xefefef, dark: 0x303030)
    static let grid = Color.dynamic(light: 0xe7e7e7, dark: 0x303030)

    // Status (reserved)
    static let good = Color(hex: 0x0aac23)
    static let warning = Color(hex: 0xfbb315)
    static let serious = Color(hex: 0xf18a59)
    static let critical = Color(hex: 0xdc3c3d)
}

extension PressureLevel {
    var color: Color {
        switch self {
        case .normal: return Palette.good
        case .warning: return Palette.warning
        case .critical: return Palette.critical
        }
    }
    var symbol: String {
        switch self {
        case .normal: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: return "Normal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
    var color: Color {
        switch self {
        case .nominal: return Palette.good
        case .fair: return Palette.warning
        case .serious: return Palette.serious
        case .critical: return Palette.critical
        @unknown default: return Palette.neutral
        }
    }
    var symbol: String {
        switch self {
        case .nominal: return "thermometer.low"
        case .fair: return "thermometer.medium"
        case .serious, .critical: return "thermometer.high"
        @unknown default: return "thermometer.medium"
        }
    }
    var explanation: String {
        switch self {
        case .nominal: return "No thermal pressure. Your Mac is running at full speed."
        case .fair: return "Slightly warm. macOS may start trimming background work."
        case .serious: return "Hot. macOS is reducing performance to cool down."
        case .critical: return "Very hot. Performance is heavily throttled."
        @unknown default: return ""
        }
    }
}
