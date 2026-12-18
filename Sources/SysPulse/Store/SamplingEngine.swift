import Foundation

/// Owns all monitors. Only ever used from the sampler queue.
final class SamplingEngine {
    private let cpu = CPUMonitor()
    private let memory = MemoryMonitor()
    private let processes = ProcessMonitor()
    private let disk = DiskMonitor()
    private let network = NetworkMonitor()

    func snapshot(includeVolumes: Bool, includeBattery: Bool, includeProcesses: Bool = true) -> Snapshot {
        let cpuSample = cpu.sample()
        let memorySample = memory.sample()
        let rows = includeProcesses ? processes.sample() : nil
        let io = disk.ioRates()
        let net = network.sample()
        return Snapshot(
            date: Date(),
            cpu: cpuSample,
            memory: memorySample,
            processes: rows,
            diskRead: io.read,
            diskWrite: io.write,
            volumes: includeVolumes ? DiskMonitor.volumes() : nil,
            network: net,
            battery: includeBattery ? BatteryMonitor.read() : nil
        )
    }
}
