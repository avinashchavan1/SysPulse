import Foundation

enum Fmt {
    /// Memory sizes (binary units, like Activity Monitor).
    private static func formatter(_ style: ByteCountFormatter.CountStyle) -> ByteCountFormatter {
        let f = ByteCountFormatter()
        f.countStyle = style
        f.allowsNonnumericFormatting = false // "0 KB", not "Zero KB"
        return f
    }
    private static let memoryFormatter = formatter(.memory)
    private static let fileFormatter = formatter(.file)

    static func bytes(_ value: UInt64) -> String {
        memoryFormatter.string(fromByteCount: Int64(clamping: value))
    }

    /// Disk sizes (decimal units, like Finder).
    static func diskBytes(_ value: Int64) -> String {
        fileFormatter.string(fromByteCount: max(0, value))
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond >= 1 else { return "0 KB/s" }
        return fileFormatter.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
    }

    /// Short, fixed-ish width rate for the menu bar: "0K", "840K", "1.2M", "35M".
    static func shortRate(_ bytesPerSecond: Double) -> String {
        let v = bytesPerSecond.isFinite ? max(0, bytesPerSecond) : 0
        let kb = v / 1000, mb = kb / 1000, gb = mb / 1000
        if gb >= 1 { return String(format: gb < 10 ? "%.1fG" : "%.0fG", gb) }
        if mb >= 1 { return String(format: mb < 10 ? "%.1fM" : "%.0fM", mb) }
        return String(format: "%.0fK", kb)
    }

    static func percent(_ value: Double, digits: Int = 0) -> String {
        String(format: "%.\(digits)f%%", value.isFinite ? value : 0)
    }

    static func duration(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    static func uptime(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let d = total / 86400, h = (total % 86400) / 3600, m = (total % 3600) / 60
        if d > 0 { return "\(d)d \(h)h \(m)m" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .standard)
    }
}
