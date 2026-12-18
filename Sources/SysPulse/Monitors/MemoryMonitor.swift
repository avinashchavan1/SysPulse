import Darwin

/// System memory, using the same breakdown as Activity Monitor.
final class MemoryMonitor {
    private let pageSize: UInt64 = {
        var size: vm_size_t = 0
        host_page_size(mach_host_self(), &size)
        return UInt64(size)
    }()
    private let total = UInt64(Sysctl.int("hw.memsize") ?? 0)

    func sample() -> MemorySample {
        var m = MemorySample()
        m.total = total

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        if kr == KERN_SUCCESS {
            let internalPages = UInt64(stats.internal_page_count)
            let purgeable = UInt64(stats.purgeable_count)
            m.app = (internalPages > purgeable ? internalPages - purgeable : 0) * pageSize
            m.wired = UInt64(stats.wire_count) * pageSize
            m.compressed = UInt64(stats.compressor_page_count) * pageSize
            m.cached = (UInt64(stats.external_page_count) + purgeable) * pageSize
            let accounted = m.app + m.wired + m.compressed + m.cached
            m.free = total > accounted ? total - accounted : 0
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            m.swapTotal = swap.xsu_total
            m.swapUsed = swap.xsu_used
        }

        let level = Sysctl.int("kern.memorystatus_vm_pressure_level") ?? 1
        m.pressure = PressureLevel(rawValue: level) ?? .normal
        if let freeLevel = Sysctl.int("kern.memorystatus_level") {
            m.pressurePercent = Double(max(0, min(100, 100 - freeLevel)))
        }
        return m
    }
}
