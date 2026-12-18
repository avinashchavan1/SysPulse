import AppKit

enum ProcessActions {
    /// Returns an error message, or nil on success.
    static func terminate(pid: Int32, force: Bool) -> String? {
        if pid <= 1 { return "This is a core part of macOS and can't be quit." }
        if let app = NSRunningApplication(processIdentifier: pid) {
            if force ? app.forceTerminate() : app.terminate() { return nil }
        }
        if kill(pid, force ? SIGKILL : SIGTERM) == 0 { return nil }
        let code = errno
        switch code {
        case EPERM:
            return "Permission denied. This process belongs to another user (usually root). "
                + "To stop it, run this in Terminal:\n\nsudo kill \(force ? "-9 " : "")\(pid)"
        case ESRCH:
            return "The process has already exited."
        default:
            return String(cString: strerror(code))
        }
    }

    /// Asks for confirmation, then quits the process. Shows an error if it fails.
    static func confirmAndTerminate(name: String, pid: Int32, force: Bool) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = force
            ? "Force quit “\(name)” (PID \(pid))?"
            : "Quit “\(name)” (PID \(pid))?"
        alert.informativeText = force
            ? "The process stops immediately. Any unsaved changes are lost."
            : "The process is asked to quit, so it can save its work first."
        alert.addButton(withTitle: force ? "Force Quit" : "Quit")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        if let error = terminate(pid: pid, force: force) {
            let failure = NSAlert()
            failure.alertStyle = .critical
            failure.messageText = "Couldn’t quit “\(name)”"
            failure.informativeText = error
            failure.runModal()
        }
    }

    static func reveal(path: String) {
        guard path.hasPrefix("/") else { return }
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
