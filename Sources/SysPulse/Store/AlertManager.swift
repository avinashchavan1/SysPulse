import Foundation
import UserNotifications

struct AlertEvent: Identifiable {
    enum Severity { case warning, critical }

    let id = UUID()
    let date: Date
    let title: String
    let message: String
    let severity: Severity
}

/// Decides when to raise alerts, with a 5-minute cooldown per alert type.
final class AlertManager {
    private var cpuHighSince: Date?
    private var lastFired: [String: Date] = [:]
    private let cooldown: TimeInterval = 300

    func evaluate(
        cpu: Double,
        pressure: PressureLevel,
        volumes: [VolumeInfo],
        topProcess: ProcessRow?,
        now: Date = Date()
    ) -> [AlertEvent] {
        let defaults = UserDefaults.standard
        var events: [AlertEvent] = []

        if defaults.bool(forKey: Prefs.alertCPUEnabled) {
            let threshold = defaults.double(forKey: Prefs.alertCPUThreshold)
            let duration = defaults.double(forKey: Prefs.alertCPUDuration)
            if cpu >= threshold {
                if cpuHighSince == nil { cpuHighSince = now }
                if let since = cpuHighSince, now.timeIntervalSince(since) >= duration, canFire("cpu", now) {
                    var message = "CPU has been above \(Int(threshold))% for \(Int(duration)) seconds."
                    if let top = topProcess {
                        message += " Busiest process: \(top.name) (\(Int(top.cpu))%)."
                    }
                    events.append(AlertEvent(date: now, title: "High CPU usage", message: message, severity: .warning))
                }
            } else {
                cpuHighSince = nil
            }
        }

        if defaults.bool(forKey: Prefs.alertPressureEnabled), pressure == .critical, canFire("memory", now) {
            events.append(AlertEvent(
                date: now,
                title: "Memory pressure is critical",
                message: "Your Mac is running out of memory. Quit apps you aren't using.",
                severity: .critical
            ))
        }

        if defaults.bool(forKey: Prefs.alertDiskEnabled) {
            let threshold = defaults.double(forKey: Prefs.alertDiskThreshold)
            for volume in volumes where volume.freePercent < threshold && canFire("disk-\(volume.id)", now) {
                events.append(AlertEvent(
                    date: now,
                    title: "Low disk space on \(volume.name)",
                    message: "Only \(Fmt.diskBytes(volume.available)) free (\(Int(volume.freePercent))%).",
                    severity: .warning
                ))
            }
        }
        return events
    }

    private func canFire(_ key: String, _ now: Date) -> Bool {
        if let last = lastFired[key], now.timeIntervalSince(last) < cooldown { return false }
        lastFired[key] = now
        return true
    }
}

enum Notifier {
    /// Notifications need a real .app bundle; `swift run` has none.
    static var isAvailable: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestAuthorization() {
        guard isAvailable else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func send(_ event: AlertEvent) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.message
        content.sound = .default
        let request = UNNotificationRequest(identifier: event.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
