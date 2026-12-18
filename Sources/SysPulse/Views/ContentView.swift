import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case overview, cpu, memory, disk, network, battery, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .disk: return "Disk"
        case .network: return "Network"
        case .battery: return "Battery & Thermal"
        case .history: return "History"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .disk: return "internaldrive"
        case .network: return "network"
        case .battery: return "battery.75"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

struct ContentView: View {
    @Environment(MetricsStore.self) private var store
    @AppStorage(Prefs.compactMode) private var compact = false
    @AppStorage("selectedTab") private var savedTab: SidebarItem = .overview

    private var selection: Binding<SidebarItem?> {
        Binding(get: { savedTab }, set: { if let item = $0 { savedTab = item } })
    }

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: selection) { item in
                Label(item.title, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .safeAreaInset(edge: .bottom) { sidebarFooter }
        } detail: {
            detail
                .controlSize(compact ? .small : .regular)
                .font(compact ? .callout : .body)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Export Processes as CSV…") { store.exportProcesses() }
                    Button("Export History as CSV…") { store.exportHistory() }
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .help("Export to CSV")
            }
            ToolbarItem(placement: .primaryAction) {
                Toggle(isOn: $compact) {
                    Label("Compact", systemImage: "rectangle.compress.vertical")
                }
                .help("Compact view")
            }
        }
        .background(WindowVisibilityReporter { store.setMainWindowVisible($0) })
        .overlay(alignment: .top) { banner }
        .animation(.easeInOut(duration: 0.25), value: store.bannerAlert?.id)
    }

    @ViewBuilder
    private var detail: some View {
        switch savedTab {
        case .overview: OverviewView()
        case .cpu: CPUView()
        case .memory: MemoryView()
        case .disk: DiskView()
        case .network: NetworkView()
        case .battery: BatteryView()
        case .history: HistoryView()
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            HStack {
                Text("CPU").foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.percent(store.cpu.total)).monospacedDigit()
            }
            SegmentedBar(segments: [BarSegment(name: "CPU", value: store.cpu.total, color: Palette.blue)], total: 100, height: 5)
            HStack {
                Text("Memory").foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.percent(store.memory.usedFraction * 100)).monospacedDigit()
            }
            SegmentedBar(segments: [BarSegment(name: "Memory", value: store.memory.usedFraction, color: Palette.blue)], total: 1, height: 5)
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var banner: some View {
        if let alert = store.bannerAlert {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: alert.severity == .critical ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(alert.severity == .critical ? Palette.critical : Palette.warning)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(alert.title).font(.callout.weight(.semibold))
                    Text(alert.message).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button {
                    store.bannerAlert = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
            }
            .padding(12)
            .frame(maxWidth: 520)
            .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
            .shadow(radius: 8, y: 2)
            .padding(.top, 10)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: alert.id) {
                try? await Task.sleep(for: .seconds(8))
                if store.bannerAlert?.id == alert.id { store.bannerAlert = nil }
            }
        }
    }
}
