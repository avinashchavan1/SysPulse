import AppKit
import UniformTypeIdentifiers

enum CSVExporter {
    static func processes(_ rows: [ProcessRow]) -> String {
        var lines = ["PID,Parent PID,Name,User,CPU %,Memory (bytes),Threads,Disk Read (B/s),Disk Write (B/s),Path"]
        for r in rows.sorted(by: { $0.cpu > $1.cpu }) {
            lines.append([
                String(r.id), String(r.ppid), escape(r.name), escape(r.user),
                String(format: "%.1f", r.cpu), String(r.memory),
                r.threads >= 0 ? String(r.threads) : "",
                String(format: "%.0f", r.diskRead), String(format: "%.0f", r.diskWrite),
                escape(r.path),
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func history(_ points: [HistoryPoint]) -> String {
        let iso = ISO8601DateFormatter()
        var lines = ["Time,CPU %,Memory %,Memory Pressure %,Download (B/s),Upload (B/s),Disk Read (B/s),Disk Write (B/s),Battery %,Top CPU,Top Memory"]
        for p in points {
            lines.append([
                iso.string(from: p.date),
                String(format: "%.1f", p.cpu), String(format: "%.1f", p.memory), String(format: "%.1f", p.pressure),
                String(format: "%.0f", p.netIn), String(format: "%.0f", p.netOut),
                String(format: "%.0f", p.diskRead), String(format: "%.0f", p.diskWrite),
                p.battery.map { String(format: "%.0f", $0) } ?? "",
                escape(p.topCPU.joined(separator: "; ")), escape(p.topMemory.joined(separator: "; ")),
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func save(_ text: String, suggestedName: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm"
        return f.string(from: Date())
    }

    private static func escape(_ field: String) -> String {
        // Scalars, not Characters: "\r\n" is one Character equal to neither "\r" nor "\n".
        guard field.unicodeScalars.contains(where: { ",\"\r\n".unicodeScalars.contains($0) }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
