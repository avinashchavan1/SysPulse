import AppKit
import Darwin

enum ProcessActions {
    /// How to go about quitting a process. Decided without touching it, so it can be tested.
    enum Plan: Equatable {
        case refuse(String)
        case quitApp   // NSRunningApplication first, kill() as fallback
        case signal
    }

    /// What happened when we tried.
    enum Outcome: Equatable {
        case done
        case refused(String)
        case needsAdmin
        case failed(String)
    }

    static func plan(pid: Int32, ownPid: Int32, isRunningApp: Bool) -> Plan {
        if pid <= 1 { return .refuse("This is a core part of macOS and can't be quit.") }
        // Refuse rather than NSApp.terminate: the menu already has Quit, and a
        // force quit of ourselves via kill would skip saving history.
        if pid == ownPid { return .refuse("To quit SysPulse, use Quit in the SysPulse menu.") }
        return isRunningApp ? .quitApp : .signal
    }

    static func outcome(killErrno code: Int32) -> Outcome {
        switch code {
        case 0: return .done
        case EPERM: return .needsAdmin
        case ESRCH: return .failed("The process has already exited.")
        default: return .failed(String(cString: strerror(code)))
        }
    }

    static func terminate(pid: Int32, force: Bool) -> Outcome {
        let app = NSRunningApplication(processIdentifier: pid)
        switch plan(pid: pid, ownPid: getpid(), isRunningApp: app != nil) {
        case .refuse(let message):
            return .refused(message)
        case .quitApp:
            if let app, force ? app.forceTerminate() : app.terminate() { return .done }
        case .signal:
            break
        }
        return outcome(killErrno: kill(pid, force ? SIGKILL : SIGTERM) == 0 ? 0 : errno)
    }

    /// Kills via `do shell script ... with administrator privileges`; macOS shows its own
    /// password dialog, so the app never sees the password. Returns nil on success or
    /// user cancel, otherwise an error message.
    static func terminateAsAdmin(pid: Int32, force: Bool) -> String? {
        guard pid > 1, pid != getpid() else { return "This process can't be quit." }
        // pid is an Int32, so only digits can end up in the script.
        let source = "do shell script \"/bin/kill -\(force ? "KILL" : "TERM") \(pid)\" with administrator privileges"
        guard let script = NSAppleScript(source: source) else { return "Couldn’t prepare the request." }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return nil }
        if (error[NSAppleScript.errorNumber] as? Int) == -128 { return nil }  // user cancelled
        return error[NSAppleScript.errorMessage] as? String ?? "The process couldn’t be quit."
    }

    /// Login name of the process owner, if it can be looked up.
    static func ownerName(pid: Int32) -> String? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0,
              let pw = getpwuid(info.kp_eproc.e_ucred.cr_uid) else { return nil }
        return String(cString: pw.pointee.pw_name)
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

        switch terminate(pid: pid, force: force) {
        case .done:
            break
        case .refused(let message), .failed(let message):
            showFailure(name: name, message: message)
        case .needsAdmin:
            let owner = ownerName(pid: pid).map { " (\($0))" } ?? ""
            let ask = NSAlert()
            ask.alertStyle = .warning
            ask.messageText = "“\(name)” belongs to another user\(owner). Quit it with administrator rights?"
            ask.informativeText = "macOS will ask for an administrator password."
            ask.addButton(withTitle: "Enter Password…")
            ask.addButton(withTitle: "Cancel")
            guard ask.runModal() == .alertFirstButtonReturn else { return }
            if let error = terminateAsAdmin(pid: pid, force: force) {
                showFailure(name: name, message: error)
            }
        }
    }

    private static func showFailure(name: String, message: String) {
        let failure = NSAlert()
        failure.alertStyle = .critical
        failure.messageText = "Couldn’t quit “\(name)”"
        failure.informativeText = message
        failure.runModal()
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
