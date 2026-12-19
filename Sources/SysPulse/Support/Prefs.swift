import AppKit

enum Prefs {
    static let refreshInterval = "refreshInterval"
    static let appearance = "appearance"
    static let compactMode = "compactMode"
    static let menuBarEnabled = "menuBarEnabled"
    static let menuBarShowCPU = "menuBarShowCPU"
    static let menuBarShowRAM = "menuBarShowRAM"
    static let menuBarShowNetwork = "menuBarShowNetwork"
    static let menuBarShowDisk = "menuBarShowDisk"
    static let menuBarShowBattery = "menuBarShowBattery"
    static let menuBarShowThermal = "menuBarShowThermal"
    static let alertCPUEnabled = "alertCPUEnabled"
    static let alertCPUThreshold = "alertCPUThreshold"
    static let alertCPUDuration = "alertCPUDuration"
    static let alertPressureEnabled = "alertPressureEnabled"
    static let alertDiskEnabled = "alertDiskEnabled"
    static let alertDiskThreshold = "alertDiskThreshold"
    static let historyEnabled = "historyEnabled"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            refreshInterval: 1.0,
            appearance: AppearanceMode.system.rawValue,
            compactMode: false,
            menuBarEnabled: true,
            menuBarShowCPU: true,
            menuBarShowRAM: true,
            menuBarShowNetwork: true,
            menuBarShowDisk: false,
            menuBarShowBattery: false,
            menuBarShowThermal: true,
            alertCPUEnabled: true,
            alertCPUThreshold: 90.0,
            alertCPUDuration: 30.0,
            alertPressureEnabled: true,
            alertDiskEnabled: true,
            alertDiskThreshold: 10.0,
            historyEnabled: true,
        ])
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    static var current: AppearanceMode {
        AppearanceMode(rawValue: UserDefaults.standard.string(forKey: Prefs.appearance) ?? "") ?? .system
    }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
