import SwiftUI

struct ProcessTableView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case all = "All"
        case topCPU = "Top 10 CPU"
        case topMemory = "Top 10 Memory"
        case mine = "My Processes"
        var id: String { rawValue }
    }

    @Environment(MetricsStore.self) private var store
    @State private var search = ""
    @State private var mode: Mode = .all
    @State private var sortOrder = [KeyPathComparator(\ProcessRow.cpu, order: .reverse)]
    @State private var selection = Set<ProcessRow.ID>()

    private var rows: [ProcessRow] {
        var list = store.processes
        if !search.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(search)
                    || String($0.id).hasPrefix(search)
                    || $0.user.localizedCaseInsensitiveContains(search)
            }
        }
        switch mode {
        case .all:
            break
        case .topCPU:
            list = Array(list.sorted { $0.cpu > $1.cpu }.prefix(10))
        case .topMemory:
            list = Array(list.sorted { $0.memory > $1.memory }.prefix(10))
        case .mine:
            let me = NSUserName()
            list = list.filter { $0.user == me }
        }
        return list.sorted(using: sortOrder)
    }

    private var selectedRow: ProcessRow? {
        guard let id = selection.first else { return nil }
        return store.processes.first { $0.id == id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Processes", systemImage: "list.bullet.rectangle").font(.headline)
                Text("\(store.processes.count) running").foregroundStyle(.secondary)
                Spacer()
                Picker("Show", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                TextField("Search name, PID or user", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 120, idealWidth: 200, maxWidth: 220)
                Button {
                    if let row = selectedRow { quit(row, force: false) }
                } label: {
                    Label("Quit", systemImage: "xmark.circle")
                }
                .disabled(selectedRow == nil)
                .fixedSize()
                .help("Quit the selected process")
                Button {
                    if let row = selectedRow { quit(row, force: true) }
                } label: {
                    Label("Force Quit", systemImage: "xmark.octagon")
                }
                .disabled(selectedRow == nil)
                .fixedSize()
                .help("Force quit the selected process")
            }
            table
                .frame(minHeight: 160, idealHeight: 400, maxHeight: .infinity)
            Text("🔒 Processes owned by other users (such as root) show estimates; macOS only lets SysPulse read exact numbers for your own processes.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Process", value: \.name) { row in
                HStack(spacing: 6) {
                    ProcessIcon(pid: row.id)
                    Text(row.name).lineLimit(1)
                    if !row.detailed {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .help("Owned by another user. Values are estimates from ps.")
                    }
                }
            }
            .width(min: 160, ideal: 240)

            TableColumn("PID", value: \.pid) { row in
                Text(String(row.id)).monospacedDigit()
            }
            .width(min: 50, ideal: 60)

            TableColumn("% CPU", value: \.cpu) { row in
                Text(String(format: "%.1f", row.cpu)).monospacedDigit()
            }
            .width(min: 50, ideal: 64)

            TableColumn("Memory", value: \.memory) { row in
                Text(Fmt.bytes(row.memory)).monospacedDigit()
            }
            .width(min: 70, ideal: 90)

            TableColumn("Threads", value: \.threads) { row in
                Text(row.threads >= 0 ? String(row.threads) : "—").monospacedDigit()
            }
            .width(min: 50, ideal: 60)

            TableColumn("Disk Read", value: \.diskRead) { row in
                Text(row.detailed ? Fmt.rate(row.diskRead) : "—").monospacedDigit()
            }
            .width(min: 70, ideal: 84)

            TableColumn("Disk Write", value: \.diskWrite) { row in
                Text(row.detailed ? Fmt.rate(row.diskWrite) : "—").monospacedDigit()
            }
            .width(min: 70, ideal: 84)

            TableColumn("User", value: \.user) { row in
                Text(row.user)
            }
            .width(min: 60, ideal: 90)
        }
        .contextMenu(forSelectionType: ProcessRow.ID.self) { ids in
            if let id = ids.first, let row = store.processes.first(where: { $0.id == id }) {
                Button("Quit “\(row.name)”") { quit(row, force: false) }
                Button("Force Quit “\(row.name)”") { quit(row, force: true) }
                Divider()
                Button("Reveal in Finder") { ProcessActions.reveal(path: row.path) }
                    .disabled(!row.path.hasPrefix("/"))
                Button("Copy PID") { ProcessActions.copy(String(row.id)) }
                Button("Copy Path") { ProcessActions.copy(row.path) }
            }
        }
    }

    private func quit(_ row: ProcessRow, force: Bool) {
        ProcessActions.confirmAndTerminate(name: row.name, pid: row.id, force: force)
    }
}
