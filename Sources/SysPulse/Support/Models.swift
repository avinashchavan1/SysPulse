import Foundation

// MARK: - Hardware

struct SystemInfo {
    var hostName: String
    var marketingName: String?
    var modelIdentifier: String
    var chip: String
    var architecture: String
    var physicalCores: Int
    var logicalCores: Int
    var performanceCores: Int
    var efficiencyCores: Int
    var totalMemory: UInt64
    var osVersion: String

    var coreDescription: String {
        if performanceCores > 0 && efficiencyCores > 0 {
            return "\(physicalCores) cores (\(performanceCores)P + \(efficiencyCores)E)"
        }
        return "\(physicalCores) cores"
    }

    static let empty = SystemInfo(
        hostName: "—", marketingName: nil, modelIdentifier: "—", chip: "—", architecture: "—",
        physicalCores: 0, logicalCores: 0, performanceCores: 0, efficiencyCores: 0,
        totalMemory: 0, osVersion: "—"
    )
}

// MARK: - CPU

struct CPUSample {
    var user: Double = 0
    var system: Double = 0
    var idle: Double = 100
    var perCore: [Double] = []

    var total: Double { min(100, user + system) }
}

// MARK: - Memory

enum PressureLevel: Int, Codable {
    case normal = 1
    case warning = 2
    case critical = 4

    var label: String {
        switch self {
        case .normal: return "Normal"
        case .warning: return "Elevated"
        case .critical: return "Critical"
        }
    }
}

struct MemorySample {
    var total: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var free: UInt64 = 0
    var swapTotal: UInt64 = 0
    var swapUsed: UInt64 = 0
    var pressure: PressureLevel = .normal
    /// 0–100, derived from the kernel's memorystatus level.
    var pressurePercent: Double = 0

    var used: UInt64 { app + wired + compressed }
    var available: UInt64 { total > used ? total - used : 0 }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

// MARK: - Processes

struct ProcessRow: Identifiable, Hashable {
    let id: Int32
    var ppid: Int32
    var name: String
    var user: String
    var path: String
    /// Percent of one core (like Activity Monitor: 200% = two full cores).
    var cpu: Double
    var memory: UInt64
    var threads: Int
    var diskRead: Double
    var diskWrite: Double
    /// True when SysPulse could read precise per-process counters (processes you own).
    var detailed: Bool
    var isApp: Bool = false

    var pid: Int32 { id }
    var diskTotal: Double { diskRead + diskWrite }
}

// MARK: - Disk

struct VolumeInfo: Identifiable, Hashable {
    var id: String
    var name: String
    var format: String
    var total: Int64
    var available: Int64
    var isInternal: Bool
    var isRoot: Bool

    var used: Int64 { max(0, total - available) }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
    var freePercent: Double { total > 0 ? Double(available) / Double(total) * 100 : 0 }
}

// MARK: - Network

struct InterfaceStat: Identifiable {
    var id: String
    var inRate: Double
    var outRate: Double
    var totalIn: UInt64
    var totalOut: UInt64
}

struct NetworkSample {
    var inRate: Double = 0
    var outRate: Double = 0
    var interfaces: [InterfaceStat] = []
}

struct ProcessNetRow: Identifiable, Hashable {
    let id: Int32
    var name: String
    var inRate: Double
    var outRate: Double

    var pid: Int32 { id }
    var total: Double { inRate + outRate }
}

// MARK: - Battery

struct BatteryInfo {
    var hasBattery = false
    var charge = 0
    var isCharging = false
    var isPluggedIn = false
    var minutesRemaining: Int?
    var cycleCount: Int?
    var designCapacity: Int?
    var fullChargeCapacity: Int?
    var temperature: Double?
    /// Watts the whole Mac is drawing from the adapter (Apple silicon telemetry).
    var systemPowerIn: Double?
    var voltage: Double?
    var amperage: Double?
    var condition: String?

    var healthPercent: Double? {
        guard let design = designCapacity, design > 0, let full = fullChargeCapacity else { return nil }
        return min(100, Double(full) / Double(design) * 100)
    }

    var watts: Double? {
        guard let v = voltage, let a = amperage else { return nil }
        return abs(v * a)
    }

    var statusText: String {
        if isCharging { return "Charging" }
        if isPluggedIn { return charge >= 95 ? "Fully charged" : "Plugged in, not charging" }
        return "On battery"
    }
}

// MARK: - Time series

struct TimedValue: Identifiable {
    var id: Date { date }
    var date: Date
    var value: Double
}

struct LivePoint: Identifiable {
    var id: Date { date }
    var date: Date
    var cpuUser: Double
    var cpuSystem: Double
    var memUsed: Double          // 0–1
    var pressure: Double         // 0–100
    var swapUsed: UInt64
    var netIn: Double
    var netOut: Double
    var diskRead: Double
    var diskWrite: Double

    var cpuTotal: Double { min(100, cpuUser + cpuSystem) }
}

struct HistoryPoint: Codable, Identifiable {
    var id: Date { date }
    var date: Date
    var cpu: Double
    var memory: Double           // percent used
    var pressure: Double
    var netIn: Double
    var netOut: Double
    var diskRead: Double
    var diskWrite: Double
    var battery: Double?
    var topCPU: [String]
    var topMemory: [String]
}

struct ProcessSeries: Identifiable {
    let id: Int32
    var name: String
    var slot: Int
    var points: [TimedValue]

    var label: String { "\(name) (\(id))" }
}

struct Snapshot {
    var date: Date
    var cpu: CPUSample
    var memory: MemorySample
    /// nil when processes were not sampled this tick (window hidden).
    var processes: [ProcessRow]?
    var diskRead: Double
    var diskWrite: Double
    var volumes: [VolumeInfo]?
    var network: NetworkSample
    var battery: BatteryInfo?
}

enum TimeWindow: Int, CaseIterable, Identifiable {
    case oneMinute = 60
    case fiveMinutes = 300
    case tenMinutes = 600

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .oneMinute: return "1 min"
        case .fiveMinutes: return "5 min"
        case .tenMinutes: return "10 min"
        }
    }
}

enum HistoryRange: Int, CaseIterable, Identifiable {
    case oneHour = 3600
    case sixHours = 21600
    case day = 86400

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .oneHour: return "1 hour"
        case .sixHours: return "6 hours"
        case .day: return "24 hours"
        }
    }
}
