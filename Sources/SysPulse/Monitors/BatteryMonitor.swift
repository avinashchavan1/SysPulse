import Foundation
import IOKit
import IOKit.ps

enum BatteryMonitor {
    static func read() -> BatteryInfo {
        var info = BatteryInfo()
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue()
        else { return info }

        for source in list as NSArray {
            guard let desc = IOPSGetPowerSourceDescription(blob, source as CFTypeRef)?
                .takeUnretainedValue() as? [String: Any],
                  (desc["Type"] as? String) == "InternalBattery"
            else { continue }

            info.hasBattery = true
            let current = (desc["Current Capacity"] as? NSNumber)?.intValue ?? 0
            let max = (desc["Max Capacity"] as? NSNumber)?.intValue ?? 100
            info.charge = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
            info.isCharging = (desc["Is Charging"] as? Bool) ?? false
            info.isPluggedIn = (desc["Power Source State"] as? String) == "AC Power"
            let toEmpty = (desc["Time to Empty"] as? NSNumber)?.intValue ?? -1
            let toFull = (desc["Time to Full Charge"] as? NSNumber)?.intValue ?? -1
            if info.isCharging, toFull > 0 {
                info.minutesRemaining = toFull
            } else if !info.isPluggedIn, toEmpty > 0 {
                info.minutesRemaining = toEmpty
            }
            info.condition = desc["BatteryHealth"] as? String
        }

        guard info.hasBattery else { return info }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return info }
        defer { IOObjectRelease(service) }

        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue()
        }
        // Newer macOS moves capacity keys into the "BatteryData" dictionary.
        let batteryData = property("BatteryData") as? [String: Any] ?? [:]
        func number(_ key: String) -> NSNumber? {
            (property(key) as? NSNumber) ?? (batteryData[key] as? NSNumber)
        }

        info.cycleCount = number("CycleCount")?.intValue
        info.designCapacity = number("DesignCapacity")?.intValue
        // NominalChargeCapacity is what System Settings calls "Maximum Capacity".
        // Apple silicon reports MaxCapacity as a percentage; the raw mAh value is separate.
        // Never fall back to a percentage when the design capacity is in mAh.
        if let raw = number("NominalChargeCapacity") ?? number("AppleRawMaxCapacity") ?? number("FullChargeCapacity") {
            info.fullChargeCapacity = raw.intValue
        } else if let max = number("MaxCapacity")?.intValue, max > 100 {
            info.fullChargeCapacity = max
        }
        if let t = number("Temperature") ?? number("VirtualTemperature") { info.temperature = t.doubleValue / 100 }
        if let telemetry = property("PowerTelemetryData") as? [String: Any],
           let milliwatts = telemetry["SystemPowerIn"] as? NSNumber, milliwatts.doubleValue > 0 {
            info.systemPowerIn = milliwatts.doubleValue / 1000
        }
        if let v = number("Voltage") { info.voltage = v.doubleValue / 1000 }
        if let a = number("InstantAmperage") ?? number("Amperage") {
            info.amperage = Double(a.int64Value) / 1000
        }
        return info
    }
}
