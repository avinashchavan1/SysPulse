import Foundation
import Darwin

/// Whole-system network throughput from interface counters.
final class NetworkMonitor {
    private var previous: [String: (inBytes: UInt32, outBytes: UInt32)] = [:]
    private var totals: [String: (inBytes: UInt64, outBytes: UInt64)] = [:]
    private var prevTime: UInt64 = 0

    static func isPhysical(_ name: String) -> Bool {
        name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }

    func sample() -> NetworkSample {
        let now = DispatchTime.now().uptimeNanoseconds
        let seconds = prevTime == 0 ? 0 : Double(now &- prevTime) / 1e9
        prevTime = now

        var current: [String: (inBytes: UInt32, outBytes: UInt32)] = [:]
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return NetworkSample() }
        defer { freeifaddrs(ifaddr) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            let ifa = ptr.pointee
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK), let data = ifa.ifa_data {
                let name = String(cString: ifa.ifa_name)
                if Self.isPhysical(name) {
                    let counters = data.assumingMemoryBound(to: if_data.self).pointee
                    current[name] = (counters.ifi_ibytes, counters.ifi_obytes)
                }
            }
            cursor = ifa.ifa_next
        }

        var sample = NetworkSample()
        for (name, cur) in current.sorted(by: { $0.key < $1.key }) {
            var inRate = 0.0, outRate = 0.0
            if seconds > 0, let prev = previous[name] {
                // 32-bit counters: wrapping subtraction survives rollover.
                let dIn = cur.inBytes &- prev.inBytes
                let dOut = cur.outBytes &- prev.outBytes
                inRate = Double(dIn) / seconds
                outRate = Double(dOut) / seconds
                var t = totals[name] ?? (0, 0)
                t.inBytes += UInt64(dIn)
                t.outBytes += UInt64(dOut)
                totals[name] = t
            }
            sample.inRate += inRate
            sample.outRate += outRate
            let t = totals[name] ?? (0, 0)
            if t.inBytes > 0 || t.outBytes > 0 || inRate > 0 || outRate > 0 {
                sample.interfaces.append(InterfaceStat(
                    id: name, inRate: inRate, outRate: outRate, totalIn: t.inBytes, totalOut: t.outBytes
                ))
            }
        }
        previous = current
        return sample
    }
}

/// Per-process network usage, from Apple's `nettop` tool.
enum NetTop {
    /// Returns nil if nettop couldn't be run.
    static func sample() -> [ProcessNetRow]? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        // -P per process, -d deltas, -x raw numbers, -L 2 two samples, -s 1 one second apart.
        task.arguments = ["-P", "-d", "-x", "-L", "2", "-s", "1", "-J", "bytes_in,bytes_out"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0, let text = String(data: data, encoding: .utf8) else { return nil }

        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let headerIndex = lines.lastIndex(where: { $0.contains("bytes_in") }) else { return [] }
        let header = lines[headerIndex]
            .split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let inIdx = header.firstIndex(of: "bytes_in"),
              let outIdx = header.firstIndex(of: "bytes_out"),
              inIdx > 0
        else { return [] }

        var rows: [Int32: ProcessNetRow] = [:]
        for line in lines[(headerIndex + 1)...] {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard fields.count > max(inIdx, outIdx) else { continue }
            let label = fields[inIdx - 1]
            guard let dot = label.lastIndex(of: "."),
                  let pid = Int32(label[label.index(after: dot)...])
            else { continue }
            let bytesIn = Double(fields[inIdx]) ?? 0
            let bytesOut = Double(fields[outIdx]) ?? 0
            if bytesIn == 0 && bytesOut == 0 { continue }
            // Samples are one second apart, so bytes == bytes per second.
            rows[pid] = ProcessNetRow(id: pid, name: String(label[..<dot]), inRate: bytesIn, outRate: bytesOut)
        }
        return Array(rows.values)
    }
}
