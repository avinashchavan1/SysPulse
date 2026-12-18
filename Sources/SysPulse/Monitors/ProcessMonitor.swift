import Foundation
import Darwin

enum MachTime {
    /// Converts Mach absolute-time ticks to nanoseconds (1.0 on Intel, ~41.67 on Apple silicon).
    static let nanosPerTick: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return tb.denom == 0 ? 1 : Double(tb.numer) / Double(tb.denom)
    }()
}

/// Lists every process. `ps` (setuid on macOS) covers processes owned by
/// other users; for your own processes, libproc gives precise CPU deltas,
/// memory footprint, threads and disk I/O.
final class ProcessMonitor {
    private var prevCPU: [Int32: UInt64] = [:]
    private var prevDisk: [Int32: (read: UInt64, write: UInt64)] = [:]
    private var prevTime: UInt64 = 0
    private var userNames: [UInt32: String] = [:]

    func sample() -> [ProcessRow] {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsedNs = prevTime == 0 ? 0 : Double(now &- prevTime)
        prevTime = now

        var nextCPU: [Int32: UInt64] = [:]
        var nextDisk: [Int32: (read: UInt64, write: UInt64)] = [:]
        var rows: [ProcessRow] = []

        for entry in Self.runPS() {
            var row = ProcessRow(
                id: entry.pid,
                ppid: entry.ppid,
                name: (entry.command as NSString).lastPathComponent,
                user: userName(entry.uid),
                path: entry.command,
                cpu: entry.cpu,
                memory: entry.rssKB * 1024,
                threads: -1,
                diskRead: 0,
                diskWrite: 0,
                detailed: false
            )

            if let usage = Self.resourceUsage(pid: entry.pid) {
                let cpuNs = UInt64(Double(usage.ri_user_time &+ usage.ri_system_time) * MachTime.nanosPerTick)
                nextCPU[entry.pid] = cpuNs
                if elapsedNs > 0, let prev = prevCPU[entry.pid], cpuNs >= prev {
                    row.cpu = Double(cpuNs - prev) / elapsedNs * 100
                }
                row.memory = usage.ri_phys_footprint

                let read = usage.ri_diskio_bytesread, write = usage.ri_diskio_byteswritten
                nextDisk[entry.pid] = (read, write)
                if elapsedNs > 0, let prev = prevDisk[entry.pid] {
                    let seconds = elapsedNs / 1e9
                    row.diskRead = read >= prev.read ? Double(read - prev.read) / seconds : 0
                    row.diskWrite = write >= prev.write ? Double(write - prev.write) / seconds : 0
                }
                row.detailed = true
            }
            if let threads = Self.threadCount(pid: entry.pid) {
                row.threads = threads
            }
            rows.append(row)
        }

        prevCPU = nextCPU
        prevDisk = nextDisk
        return rows
    }

    private func userName(_ uid: UInt32) -> String {
        if let cached = userNames[uid] { return cached }
        var name = String(uid)
        if let pw = getpwuid(uid) {
            name = String(cString: pw.pointee.pw_name)
        }
        userNames[uid] = name
        return name
    }

    // MARK: ps

    struct PSEntry {
        var pid: Int32
        var ppid: Int32
        var uid: UInt32
        var cpu: Double
        var rssKB: UInt64
        var command: String
    }

    static func runPS() -> [PSEntry] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-axo", "pid=,ppid=,uid=,%cpu=,rss=,comm="]
        task.environment = ["LC_ALL": "C"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let psPid = task.processIdentifier

        guard let text = String(data: data, encoding: .utf8) else { return [] }
        var result: [PSEntry] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true)
            guard parts.count == 6,
                  let pid = Int32(parts[0]),
                  let ppid = Int32(parts[1]),
                  let uid = UInt32(parts[2]),
                  let rss = UInt64(parts[4]),
                  pid != psPid
            else { continue }
            result.append(PSEntry(
                pid: pid,
                ppid: ppid,
                uid: uid,
                cpu: Double(parts[3]) ?? 0,
                rssKB: rss,
                command: parts[5].trimmingCharacters(in: .whitespaces)
            ))
        }
        return result
    }

    // MARK: libproc

    static func resourceUsage(pid: Int32) -> rusage_info_v4? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return result == 0 ? info : nil
    }

    static func threadCount(pid: Int32) -> Int? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        let read = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size)
        return read == size ? Int(info.pti_threadnum) : nil
    }
}
