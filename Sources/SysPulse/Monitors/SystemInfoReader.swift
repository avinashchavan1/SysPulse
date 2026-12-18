import Foundation
import Darwin

enum Sysctl {
    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return buffer.withUnsafeBufferPointer { ptr in
            ptr.baseAddress.map { String(cString: $0) }
        }
    }

    /// Reads 32- or 64-bit integer sysctls.
    static func int(_ name: String) -> Int? {
        var value: Int64 = 0
        var size = MemoryLayout<Int64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }
}

enum SystemInfoReader {
    static func read() -> SystemInfo {
        let physical = Sysctl.int("hw.physicalcpu") ?? ProcessInfo.processInfo.processorCount
        let logical = Sysctl.int("hw.logicalcpu") ?? ProcessInfo.processInfo.activeProcessorCount

        var perf = 0, eff = 0
        if (Sysctl.int("hw.nperflevels") ?? 1) > 1 {
            perf = Sysctl.int("hw.perflevel0.physicalcpu") ?? 0
            eff = Sysctl.int("hw.perflevel1.physicalcpu") ?? 0
        }

        #if arch(arm64)
        let arch = "Apple silicon (arm64)"
        #else
        let arch = "Intel (x86_64)"
        #endif

        let v = ProcessInfo.processInfo.operatingSystemVersion
        let hostName = Host.current().localizedName ?? ProcessInfo.processInfo.hostName

        return SystemInfo(
            hostName: hostName,
            marketingName: marketingName(),
            modelIdentifier: Sysctl.string("hw.model") ?? "Mac",
            chip: Sysctl.string("machdep.cpu.brand_string") ?? "Unknown",
            architecture: arch,
            physicalCores: physical,
            logicalCores: logical,
            performanceCores: perf,
            efficiencyCores: eff,
            totalMemory: UInt64(Sysctl.int("hw.memsize") ?? 0),
            osVersion: "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        )
    }

    /// "MacBook Pro" etc., from system_profiler (runs once, in the background).
    private static func marketingName() -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        task.arguments = ["SPHardwareDataType", "-json"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let items = json["SPHardwareDataType"] as? [[String: Any]],
            let first = items.first
        else { return nil }
        return first["machine_name"] as? String
    }
}
