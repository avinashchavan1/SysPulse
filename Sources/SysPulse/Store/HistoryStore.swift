import Foundation

/// Saves the last 24 hours of history to ~/Library/Application Support/SysPulse.
enum HistoryStore {
    static let retention: TimeInterval = 24 * 60 * 60

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("SysPulse", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [HistoryPoint] {
        guard let data = try? Data(contentsOf: fileURL),
              let points = try? JSONDecoder().decode([HistoryPoint].self, from: data)
        else { return [] }
        return pruned(points)
    }

    static func save(_ points: [HistoryPoint]) {
        guard let data = try? JSONEncoder().encode(points) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    static func pruned(_ points: [HistoryPoint], now: Date = Date()) -> [HistoryPoint] {
        let cutoff = now.addingTimeInterval(-retention)
        guard let first = points.firstIndex(where: { $0.date >= cutoff }) else { return [] }
        return Array(points[first...])
    }

    /// Averages into at most `maxCount` buckets so charts stay fast. Each bucket's
    /// top-process lists come from its busiest moment.
    static func downsample(_ points: [HistoryPoint], maxCount: Int) -> [HistoryPoint] {
        guard points.count > maxCount, maxCount > 0 else { return points }
        let size = Int((Double(points.count) / Double(maxCount)).rounded(.up))
        return stride(from: 0, to: points.count, by: size).compactMap { start in
            let chunk = points[start..<min(start + size, points.count)]
            guard let first = chunk.first, let peak = chunk.max(by: { $0.cpu < $1.cpu }) else { return nil }
            let n = Double(chunk.count)
            func avg(_ key: (HistoryPoint) -> Double) -> Double { chunk.reduce(0) { $0 + key($1) } / n }
            let batteries = chunk.compactMap(\.battery)
            return HistoryPoint(
                date: first.date,
                cpu: avg(\.cpu),
                memory: avg(\.memory),
                pressure: avg(\.pressure),
                netIn: avg(\.netIn),
                netOut: avg(\.netOut),
                diskRead: avg(\.diskRead),
                diskWrite: avg(\.diskWrite),
                battery: batteries.isEmpty ? nil : batteries.reduce(0, +) / Double(batteries.count),
                topCPU: peak.topCPU,
                topMemory: peak.topMemory
            )
        }
    }
}

/// Collects per-tick values and averages them into one history point.
struct HistoryAccumulator {
    var start = Date()
    var count = 0
    var cpu = 0.0, memory = 0.0, pressure = 0.0
    var netIn = 0.0, netOut = 0.0, diskRead = 0.0, diskWrite = 0.0

    mutating func add(_ s: Snapshot) {
        count += 1
        cpu += s.cpu.total
        memory += s.memory.usedFraction * 100
        pressure += s.memory.pressurePercent
        netIn += s.network.inRate
        netOut += s.network.outRate
        diskRead += s.diskRead
        diskWrite += s.diskWrite
    }

    func makePoint(date: Date, battery: Double?, topCPU: [String], topMemory: [String]) -> HistoryPoint {
        let n = Double(max(count, 1))
        return HistoryPoint(
            date: date, cpu: cpu / n, memory: memory / n, pressure: pressure / n,
            netIn: netIn / n, netOut: netOut / n, diskRead: diskRead / n, diskWrite: diskWrite / n,
            battery: battery, topCPU: topCPU, topMemory: topMemory
        )
    }
}
