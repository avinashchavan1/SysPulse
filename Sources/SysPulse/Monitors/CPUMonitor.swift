import Darwin

/// Per-core CPU load from host_processor_info, as deltas between samples.
final class CPUMonitor {
    private var previous: [[UInt32]] = []

    func sample() -> CPUSample {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return CPUSample() }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(UInt(bitPattern: info)),
                vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            )
        }

        let states = Int(CPU_STATE_MAX)
        var current: [[UInt32]] = []
        current.reserveCapacity(Int(cpuCount))
        for core in 0..<Int(cpuCount) {
            var ticks: [UInt32] = []
            for state in 0..<states {
                ticks.append(UInt32(bitPattern: info[core * states + state]))
            }
            current.append(ticks)
        }

        guard previous.count == current.count else {
            previous = current
            return CPUSample(perCore: Array(repeating: 0, count: current.count))
        }

        let userIdx = Int(CPU_STATE_USER), sysIdx = Int(CPU_STATE_SYSTEM)
        let idleIdx = Int(CPU_STATE_IDLE), niceIdx = Int(CPU_STATE_NICE)

        var sumUser = 0.0, sumSystem = 0.0, sumIdle = 0.0
        var perCore: [Double] = []
        for (cur, prev) in zip(current, previous) {
            // Wrapping subtraction handles 32-bit tick counter rollover.
            let user = Double(cur[userIdx] &- prev[userIdx]) + Double(cur[niceIdx] &- prev[niceIdx])
            let system = Double(cur[sysIdx] &- prev[sysIdx])
            let idle = Double(cur[idleIdx] &- prev[idleIdx])
            let total = user + system + idle
            perCore.append(total > 0 ? (user + system) / total * 100 : 0)
            sumUser += user
            sumSystem += system
            sumIdle += idle
        }
        previous = current

        let grand = sumUser + sumSystem + sumIdle
        guard grand > 0 else { return CPUSample(perCore: perCore) }
        return CPUSample(
            user: sumUser / grand * 100,
            system: sumSystem / grand * 100,
            idle: sumIdle / grand * 100,
            perCore: perCore
        )
    }
}
