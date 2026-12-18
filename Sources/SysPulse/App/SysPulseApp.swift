import SwiftUI
import UserNotifications

@main
struct SysPulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(Prefs.menuBarEnabled) private var menuBarEnabled = true
    private let store = MetricsStore.shared

    var body: some Scene {
        Window("SysPulse", id: "main") {
            ContentView()
                .environment(store)
                .frame(minWidth: 1180, minHeight: 720)
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .importExport) {
                Button("Export Processes as CSV…") { store.exportProcesses() }
                    .keyboardShortcut("e", modifiers: [.command])
                Button("Export History as CSV…") { store.exportHistory() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView().environment(store)
        }

        MenuBarExtra(isInserted: $menuBarEnabled) {
            MenuBarView().environment(store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by a SwiftUI view that can see `openWindow`; AppKit has no other
    /// way to reopen a SwiftUI `Window` scene once it is closed.
    static var openMainWindow: (() -> Void)?
    private var sigtermSource: DispatchSourceSignal?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            AppDelegate.openMainWindow?()
            NSApp.activate()
        }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        // Needed when started with `swift run` (no .app bundle).
        NSApp.setActivationPolicy(.regular)
        AppearanceMode.current.apply()
        if Notifier.isAvailable {
            UNUserNotificationCenter.current().delegate = self
            Notifier.requestAuthorization()
        }
        MetricsStore.shared.start()
        // `kill`/`pkill` send SIGTERM, which skips willTerminate; route it
        // through a normal quit so history is saved.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigtermSource = source
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: Prefs.menuBarEnabled)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
