import AppKit
import Observation
import SwiftUI

/// Single source of truth for the UI. Sampling happens on a background
/// queue; results are applied on the main thread.
@Observable
final class MetricsStore {
    static let shared = MetricsStore()

    // Hardware
    var systemInfo: SystemInfo = .empty

    // Live values
    var cpu = CPUSample()
    var memory = MemorySample()
    var processes: [ProcessRow] = []
    var appIcons: [Int32: NSImage] = [:]
    var volumes: [VolumeInfo] = []
    var diskReadRate = 0.0
    var diskWriteRate = 0.0
    var network = NetworkSample()
    var netProcesses: [ProcessNetRow] = []
    var netProcessesAvailable = true
    var battery = BatteryInfo()
    var thermalState: ProcessInfo.ThermalState = .nominal
    var lastUpdated: Date?

    // Time series
    var live: [LivePoint] = []
    var processSeries: [ProcessSeries] = []
    var history: [HistoryPoint] = []

    // Alerts
    var recentAlerts: [AlertEvent] = []
    var bannerAlert: AlertEvent?

    static let liveCapacity = 600          // 10 minutes at 1 s
    static let historyInterval: TimeInterval = 10

    @ObservationIgnored private let engine = SamplingEngine()
    @ObservationIgnored private let samplerQueue = DispatchQueue(label: "syspulse.sampler", qos: .utility)
    @ObservationIgnored private let netQueue = DispatchQueue(label: "syspulse.nettop", qos: .utility)
    @ObservationIgnored private let alerts = AlertManager()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var sampling = false
    @ObservationIgnored private var nextVolumeRefresh = Date.distantPast
    @ObservationIgnored private var nextBatteryRefresh = Date.distantPast
    @ObservationIgnored private var nextHiddenProcessRefresh = Date.distantPast
    @ObservationIgnored private var accumulator = HistoryAccumulator()
    @ObservationIgnored private var lastHistorySave = Date()
    @ObservationIgnored private var appNames: [Int32: String] = [:]
    @ObservationIgnored private var appInfoCounter = 0
    @ObservationIgnored private var cpuTrails: [Int32: [TimedValue]] = [:]
    @ObservationIgnored private var slotOwners: [Int32?] = Array(repeating: nil, count: 5)
    @ObservationIgnored private var netRequests = 0
    @ObservationIgnored private var netLoopRunning = false

    // Heavy view-only data is published only while a window or the menu bar
    // panel is on screen. SwiftUI keeps closed windows' view graphs alive, so
    // publishing 800+ process rows every second with nothing visible burned
    // ~15% CPU re-diffing an invisible Table.
    @ObservationIgnored private(set) var latestRows: [ProcessRow] = []
    @ObservationIgnored private var liveBuffer: [LivePoint] = []
    @ObservationIgnored private var latestSeries: [ProcessSeries] = []
    @ObservationIgnored private var windowVisible = false
    @ObservationIgnored private var menuPanelVisible = false
    private var uiActive: Bool { windowVisible || menuPanelVisible }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        Prefs.registerDefaults()
        history = HistoryStore.load()
        thermalState = ProcessInfo.processInfo.thermalState

        samplerQueue.async {
            let info = SystemInfoReader.read()
            DispatchQueue.main.async { self.systemInfo = info }
        }

        NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.thermalState = ProcessInfo.processInfo.thermalState
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.saveHistory(synchronously: true)
        }

        tick()
        scheduleTimer()
    }

    /// Call again after the refresh interval changes.
    func scheduleTimer() {
        timer?.invalidate()
        let interval = max(0.5, UserDefaults.standard.double(forKey: Prefs.refreshInterval))
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = interval * 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard !sampling else { return }
        sampling = true
        let now = Date()
        let includeVolumes = now >= nextVolumeRefresh
        let includeBattery = now >= nextBatteryRefresh
        if includeVolumes { nextVolumeRefresh = now.addingTimeInterval(10) }
        if includeBattery { nextBatteryRefresh = now.addingTimeInterval(15) }
        // With nothing on screen, the process list only feeds alerts and
        // history, so a 5 s cadence is plenty and saves a `ps` run per second.
        let includeProcesses = uiActive || now >= nextHiddenProcessRefresh
        if includeProcesses { nextHiddenProcessRefresh = now.addingTimeInterval(5) }

        let engine = self.engine
        samplerQueue.async {
            let snapshot = engine.snapshot(includeVolumes: includeVolumes, includeBattery: includeBattery, includeProcesses: includeProcesses)
            DispatchQueue.main.async {
                self.apply(snapshot)
                self.sampling = false
            }
        }
    }

    // MARK: Applying samples

    private func apply(_ s: Snapshot) {
        let sampledProcesses = s.processes != nil
        var rows = s.processes ?? latestRows
        if sampledProcesses { refreshAppInfo() }
        for i in rows.indices where sampledProcesses {
            if let name = appNames[rows[i].id] {
                rows[i].name = name
                rows[i].isApp = true
            }
        }

        latestRows = rows
        cpu = s.cpu
        memory = s.memory
        diskReadRate = s.diskRead
        diskWriteRate = s.diskWrite
        network = s.network
        if let v = s.volumes { volumes = v }
        if let b = s.battery { battery = b }
        lastUpdated = s.date

        liveBuffer.append(LivePoint(
            date: s.date,
            cpuUser: s.cpu.user,
            cpuSystem: s.cpu.system,
            memUsed: s.memory.usedFraction,
            pressure: s.memory.pressurePercent,
            swapUsed: s.memory.swapUsed,
            netIn: s.network.inRate,
            netOut: s.network.outRate,
            diskRead: s.diskRead,
            diskWrite: s.diskWrite
        ))
        if liveBuffer.count > Self.liveCapacity {
            liveBuffer.removeFirst(liveBuffer.count - Self.liveCapacity)
        }

        if sampledProcesses { updateProcessSeries(rows, date: s.date) }
        if uiActive { publishViewData() }
        recordHistory(s, rows: rows)
        raiseAlerts(rows: rows)
    }

    /// Pushes the buffered heavy data to the observed properties, without
    /// row animations (animating 800 row moves each second looks jittery).
    private func publishViewData() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            processes = latestRows
            processSeries = latestSeries
            live = liveBuffer
        }
    }

    func setMainWindowVisible(_ visible: Bool) {
        guard visible != windowVisible else { return }
        windowVisible = visible
        if visible {
            publishViewData()
            if netRequests > 0 && !netLoopRunning {
                netLoopRunning = true
                netLoop()
            }
        }
    }

    func setMenuPanelVisible(_ visible: Bool) {
        guard visible != menuPanelVisible else { return }
        menuPanelVisible = visible
        if visible { publishViewData() }
    }

    private func refreshAppInfo() {
        appInfoCounter += 1
        guard appNames.isEmpty || appInfoCounter % 5 == 0 else { return }
        var names: [Int32: String] = [:]
        var icons: [Int32: NSImage] = [:]
        for app in NSWorkspace.shared.runningApplications {
            let pid = app.processIdentifier
            if let name = app.localizedName { names[pid] = name }
            if let icon = appIcons[pid] ?? app.icon { icons[pid] = icon }
        }
        appNames = names
        // Reassigning invalidates every icon cell; only do it when apps changed.
        if Set(icons.keys) != Set(appIcons.keys) { appIcons = icons }
    }

    /// Keeps a 10-minute CPU trail per process and exposes the current top 5.
    /// Each process keeps its chart color while it stays in the top 5.
    private func updateProcessSeries(_ rows: [ProcessRow], date: Date) {
        let cutoff = date.addingTimeInterval(-Double(TimeWindow.tenMinutes.rawValue))
        var alive = Set<Int32>()
        for row in rows {
            alive.insert(row.id)
            if row.cpu >= 0.1 || cpuTrails[row.id] != nil {
                cpuTrails[row.id, default: []].append(TimedValue(date: date, value: row.cpu))
            }
        }
        for (pid, trail) in cpuTrails {
            if !alive.contains(pid) {
                cpuTrails[pid] = nil
            } else if let first = trail.first, first.date < cutoff {
                cpuTrails[pid] = trail.filter { $0.date >= cutoff }
            }
        }

        let top = rows.sorted { $0.cpu > $1.cpu }.prefix(5).filter { $0.cpu > 0 }
        let topIDs = Set(top.map(\.id))
        for i in slotOwners.indices {
            if let owner = slotOwners[i], !topIDs.contains(owner) { slotOwners[i] = nil }
        }
        for row in top where !slotOwners.contains(row.id) {
            if let free = slotOwners.firstIndex(where: { $0 == nil }) { slotOwners[free] = row.id }
        }
        latestSeries = top.compactMap { row in
            guard let slot = slotOwners.firstIndex(of: row.id) else { return nil }
            return ProcessSeries(id: row.id, name: row.name, slot: slot, points: cpuTrails[row.id] ?? [])
        }
    }

    private func recordHistory(_ s: Snapshot, rows: [ProcessRow]) {
        guard UserDefaults.standard.bool(forKey: Prefs.historyEnabled) else { return }
        accumulator.add(s)
        guard s.date.timeIntervalSince(accumulator.start) >= Self.historyInterval else { return }

        let topCPU = rows.sorted { $0.cpu > $1.cpu }.prefix(3).map { "\($0.name) \(Fmt.percent($0.cpu))" }
        let topMemory = rows.sorted { $0.memory > $1.memory }.prefix(3).map { "\($0.name) \(Fmt.bytes($0.memory))" }
        let point = accumulator.makePoint(
            date: s.date,
            battery: battery.hasBattery ? Double(battery.charge) : nil,
            topCPU: topCPU,
            topMemory: topMemory
        )
        history.append(point)
        if let first = history.first, s.date.timeIntervalSince(first.date) > HistoryStore.retention {
            history = HistoryStore.pruned(history, now: s.date)
        }
        accumulator = HistoryAccumulator(start: s.date)

        if s.date.timeIntervalSince(lastHistorySave) > 60 {
            lastHistorySave = s.date
            saveHistory()
        }
    }

    private func raiseAlerts(rows: [ProcessRow]) {
        let events = alerts.evaluate(
            cpu: cpu.total,
            pressure: memory.pressure,
            volumes: volumes,
            topProcess: rows.max { $0.cpu < $1.cpu }
        )
        for event in events {
            recentAlerts.insert(event, at: 0)
            bannerAlert = event
            Notifier.send(event)
        }
        if recentAlerts.count > 50 { recentAlerts.removeLast(recentAlerts.count - 50) }
    }

    // MARK: Per-process network (nettop runs only while a view needs it)

    func beginNetworkProcessSampling() {
        netRequests += 1
        if !netLoopRunning && windowVisible {
            netLoopRunning = true
            netLoop()
        }
    }

    func endNetworkProcessSampling() {
        netRequests = max(0, netRequests - 1)
    }

    private func netLoop() {
        guard netRequests > 0, windowVisible else {
            netLoopRunning = false
            return
        }
        netQueue.async {
            let rows = NetTop.sample()
            DispatchQueue.main.async {
                if var rows {
                    // nettop truncates names; prefer the app name, then ps's full name.
                    let fullNames = Dictionary(self.latestRows.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
                    for i in rows.indices {
                        if let name = self.appNames[rows[i].id] ?? fullNames[rows[i].id] { rows[i].name = name }
                    }
                    self.netProcesses = rows
                    self.netProcessesAvailable = true
                } else {
                    self.netProcessesAvailable = false
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.netLoop() }
            }
        }
    }

    // MARK: Helpers for views

    func liveSeries(_ window: TimeWindow, _ value: (LivePoint) -> Double) -> [TimedValue] {
        let start = (lastUpdated ?? Date()).addingTimeInterval(-Double(window.rawValue))
        return live.filter { $0.date >= start }.map { TimedValue(date: $0.date, value: value($0)) }
    }

    func liveDomain(_ window: TimeWindow) -> ClosedRange<Date> {
        let end = lastUpdated ?? Date()
        return end.addingTimeInterval(-Double(window.rawValue))...end
    }

    func trail(for series: ProcessSeries, window: TimeWindow) -> [TimedValue] {
        let start = (lastUpdated ?? Date()).addingTimeInterval(-Double(window.rawValue))
        return series.points.filter { $0.date >= start }
    }

    var rootVolume: VolumeInfo? { volumes.first(where: \.isRoot) ?? volumes.first }

    var networkReceivedTotal: UInt64 { network.interfaces.reduce(0) { $0 + $1.totalIn } }
    var networkSentTotal: UInt64 { network.interfaces.reduce(0) { $0 + $1.totalOut } }

    // MARK: History & export

    func saveHistory(synchronously: Bool = false) {
        let snapshot = history
        if synchronously {
            HistoryStore.save(snapshot)
        } else {
            DispatchQueue.global(qos: .background).async { HistoryStore.save(snapshot) }
        }
    }

    func clearHistory() {
        history = []
        accumulator = HistoryAccumulator()
        saveHistory()
    }

    func exportProcesses() {
        CSVExporter.save(CSVExporter.processes(latestRows), suggestedName: "SysPulse Processes \(CSVExporter.timestamp()).csv")
    }

    func exportHistory() {
        CSVExporter.save(CSVExporter.history(history), suggestedName: "SysPulse History \(CSVExporter.timestamp()).csv")
    }

    func sendTestAlert() {
        let event = AlertEvent(
            date: Date(),
            title: "SysPulse test alert",
            message: "Alerts are working. CPU is at \(Fmt.percent(cpu.total)).",
            severity: .warning
        )
        recentAlerts.insert(event, at: 0)
        bannerAlert = event
        Notifier.send(event)
    }
}
