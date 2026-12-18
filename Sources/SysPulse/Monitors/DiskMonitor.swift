import Foundation
import IOKit

final class DiskMonitor {
    private var previous: (read: UInt64, write: UInt64, time: UInt64)?

    /// Bytes per second read/written across all physical disks.
    func ioRates() -> (read: Double, write: Double) {
        let totals = Self.readTotals()
        let now = DispatchTime.now().uptimeNanoseconds
        defer { previous = (totals.read, totals.write, now) }
        guard let prev = previous else { return (0, 0) }
        let seconds = Double(now &- prev.time) / 1e9
        guard seconds > 0 else { return (0, 0) }
        let read = totals.read >= prev.read ? Double(totals.read - prev.read) / seconds : 0
        let write = totals.write >= prev.write ? Double(totals.write - prev.write) / seconds : 0
        return (read, write)
    }

    static func readTotals() -> (read: UInt64, write: UInt64) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator
        ) == KERN_SUCCESS else { return (0, 0) }
        defer { IOObjectRelease(iterator) }

        var read: UInt64 = 0, write: UInt64 = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            if let stats = IORegistryEntryCreateCFProperty(
                service, "Statistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? [String: Any] {
                read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                write += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return (read, write)
    }

    static func volumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey, .volumeLocalizedNameKey, .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsInternalKey, .volumeLocalizedFormatDescriptionKey, .volumeIsBrowsableKey,
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]
        ) else { return [] }

        var result: [VolumeInfo] = []
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if v.volumeIsBrowsable == false { continue }
            guard let total = v.volumeTotalCapacity, total > 0 else { continue }
            var available = Int64(v.volumeAvailableCapacity ?? 0)
            if let important = v.volumeAvailableCapacityForImportantUsage, important > 0 {
                available = important
            }
            result.append(VolumeInfo(
                id: url.path,
                name: v.volumeLocalizedName ?? v.volumeName ?? url.lastPathComponent,
                format: v.volumeLocalizedFormatDescription ?? "",
                total: Int64(total),
                available: available,
                isInternal: v.volumeIsInternal ?? false,
                isRoot: url.path == "/"
            ))
        }
        return result.sorted { $0.isRoot && !$1.isRoot }
    }
}
