import SwiftUI
import AppKit
import UserNotifications
import ServiceManagement

@main
struct SystemMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

// MARK: - Metrics & Settings Keys

enum Metric: String, CaseIterable {
    case hdd = "HDD", ram = "RAM", cpu = "CPU", temp = "TEMP"

    var showKey: String {
        switch self {
        case .hdd: return "showHDDIndicator"
        case .ram: return "showRAMIndicator"
        case .cpu: return "showCPUIndicator"
        case .temp: return "showTempIndicator"
        }
    }

    var pollKey: String {
        switch self {
        case .hdd: return "hddPollInterval"
        case .ram: return "ramPollInterval"
        case .cpu: return "cpuPollInterval"
        case .temp: return "tempPollInterval"
        }
    }

    var minimumPollInterval: Double { self == .hdd ? 10.0 : 1.0 }

    var placeholder: String {
        switch self {
        case .hdd, .ram:
            return UserDefaults.standard.bool(forKey: "showUsedPercent") ? "--%" : "-- GB"
        case .cpu: return "--%"
        case .temp: return "--°C"
        }
    }

    /// SF Symbol shown in front of the value instead of a text label.
    var symbolName: String {
        switch self {
        case .hdd: return "internaldrive"
        case .ram: return "memorychip"
        case .cpu: return "cpu"
        case .temp: return "thermometer.medium"
        }
    }
}

private let thresholdKeys = [
    "thresholdWarning", "thresholdCritical", "hddPercentWarning", "hddPercentCritical",
    "ramThresholdWarning", "ramThresholdCritical", "ramPercentWarning", "ramPercentCritical",
    "cpuThresholdWarning", "cpuThresholdCritical", "tempThresholdWarning", "tempThresholdCritical",
]

private let defaultSettings: [String: Any] = [
    "thresholdWarning": 20.0,
    "thresholdCritical": 5.0,
    "hddPercentWarning": 90.0,
    "hddPercentCritical": 97.0,
    "ramThresholdWarning": 4.0,
    "ramThresholdCritical": 1.5,
    "ramPercentWarning": 85.0,
    "ramPercentCritical": 95.0,
    "cpuThresholdWarning": 80.0,
    "cpuThresholdCritical": 95.0,
    "tempThresholdWarning": 80.0,
    "tempThresholdCritical": 95.0,
    "showHDDIndicator": true,
    "showRAMIndicator": true,
    "showCPUIndicator": true,
    "showTempIndicator": true,
    "showUsedPercent": false,
    "hddPollInterval": 300.0,
    "ramPollInterval": 5.0,
    "cpuPollInterval": 2.0,
    "tempPollInterval": 5.0,
]

/// The settings that change what the menu bar shows. Compared on every UserDefaults change,
/// so unrelated writes (window frames, status item positions) do nothing.
private struct SettingsSnapshot: Equatable {
    var visible: [Metric]
    var intervals: [Double]
    var thresholds: [Double]
    var showUsedPercent: Bool

    static func current() -> SettingsSnapshot {
        let defaults = UserDefaults.standard
        return SettingsSnapshot(
            visible: Metric.allCases.filter { defaults.bool(forKey: $0.showKey) },
            intervals: Metric.allCases.map { defaults.double(forKey: $0.pollKey) },
            thresholds: thresholdKeys.map { defaults.double(forKey: $0) },
            showUsedPercent: defaults.bool(forKey: "showUsedPercent")
        )
    }
}

final class DecimalFormatter: NumberFormatter, @unchecked Sendable {
    static let shared = DecimalFormatter()

    override init() {
        super.init()
        self.numberStyle = .decimal
        self.minimumFractionDigits = 0
        self.maximumFractionDigits = 1
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Login item and notification state, read from the system (not stored):
/// registration can fail or wait for user approval, and the user can turn notifications off.
final class SystemStatus: ObservableObject {
    @Published var loginItemStatus = SMAppService.mainApp.status
    @Published var notificationsDenied = false

    func refresh() {
        loginItemStatus = SMAppService.mainApp.status
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            DispatchQueue.main.async { self.notificationsDenied = denied }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Launch at login error: \(error)")
        }
        loginItemStatus = SMAppService.mainApp.status
    }
}

// MARK: - Settings UI
struct SettingsView: View {
    @AppStorage("thresholdWarning") private var hddWarningGB: Double = 20.0
    @AppStorage("thresholdCritical") private var hddCriticalGB: Double = 5.0
    @AppStorage("hddPercentWarning") private var hddWarningPercent: Double = 90.0
    @AppStorage("hddPercentCritical") private var hddCriticalPercent: Double = 97.0

    @AppStorage("ramThresholdWarning") private var ramWarningGB: Double = 4.0
    @AppStorage("ramThresholdCritical") private var ramCriticalGB: Double = 1.5
    @AppStorage("ramPercentWarning") private var ramWarningPercent: Double = 85.0
    @AppStorage("ramPercentCritical") private var ramCriticalPercent: Double = 95.0

    @AppStorage("cpuThresholdWarning") private var cpuThresholdWarning: Double = 80.0
    @AppStorage("cpuThresholdCritical") private var cpuThresholdCritical: Double = 95.0

    @AppStorage("tempThresholdWarning") private var tempThresholdWarning: Double = 80.0
    @AppStorage("tempThresholdCritical") private var tempThresholdCritical: Double = 95.0

    @AppStorage("showHDDIndicator") private var showHDDIndicator: Bool = true
    @AppStorage("showRAMIndicator") private var showRAMIndicator: Bool = true
    @AppStorage("showCPUIndicator") private var showCPUIndicator: Bool = true
    @AppStorage("showTempIndicator") private var showTempIndicator: Bool = true

    @AppStorage("showUsedPercent") private var showUsedPercent: Bool = false

    @AppStorage("hddPollInterval") private var hddPollInterval: Double = 300.0
    @AppStorage("ramPollInterval") private var ramPollInterval: Double = 5.0
    @AppStorage("cpuPollInterval") private var cpuPollInterval: Double = 2.0
    @AppStorage("tempPollInterval") private var tempPollInterval: Double = 5.0

    @ObservedObject var status: SystemStatus

    private var visibleCount: Int {
        [showHDDIndicator, showRAMIndicator, showCPUIndicator, showTempIndicator].filter { $0 }.count
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { status.loginItemStatus == .enabled || status.loginItemStatus == .requiresApproval },
            set: { status.setLaunchAtLogin($0) }
        )
    }

    /// The last visible indicator cannot be turned off here: the app would quit.
    private func indicatorToggle(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn)
            .disabled(isOn.wrappedValue && visibleCount == 1)
    }

    private func thresholdRow(color: Color, label: String, value: Binding<Double>) -> some View {
        HStack {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(label)
            Spacer()
            TextField("", value: value, formatter: DecimalFormatter.shared)
                .textFieldStyle(.roundedBorder)
                .frame(width: 70)
                .multilineTextAlignment(.trailing)
        }
    }

    private func thresholdSection(_ title: String, warning: Binding<Double>, critical: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                thresholdRow(color: .yellow.opacity(0.70), label: "Warning:", value: warning)
                thresholdRow(color: .red.opacity(0.70), label: "Critical:", value: critical)
            }
            .padding(.horizontal, 5)
        }
    }

    private func intervalRow(label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("s", value: value, formatter: DecimalFormatter.shared)
                .textFieldStyle(.roundedBorder)
                .frame(width: 70)
                .multilineTextAlignment(.trailing)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {

                Text("Active Indicators")
                    .font(.headline)
                HStack {
                    indicatorToggle("HDD", isOn: $showHDDIndicator)
                    Spacer()
                    indicatorToggle("RAM", isOn: $showRAMIndicator)
                    Spacer()
                    indicatorToggle("CPU", isOn: $showCPUIndicator)
                    Spacer()
                    indicatorToggle("TEMP", isOn: $showTempIndicator)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("General")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Show used % instead of available GB", isOn: $showUsedPercent)
                    Toggle("Launch at Login", isOn: launchAtLoginBinding)
                    if status.loginItemStatus == .requiresApproval {
                        HStack {
                            Text("Allow System Monitor in Login Items.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                                .controlSize(.small)
                        }
                    }
                    if status.notificationsDenied {
                        HStack {
                            Text("Notifications are off. Critical alerts will not appear.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Button("Open Notifications") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
                .padding(.horizontal, 5)

                Divider()

                if showUsedPercent {
                    thresholdSection("HDD Thresholds (Used %)", warning: $hddWarningPercent, critical: $hddCriticalPercent)
                    Divider()
                    thresholdSection("RAM Thresholds (Used %)", warning: $ramWarningPercent, critical: $ramCriticalPercent)
                } else {
                    thresholdSection("HDD Thresholds (Available GB)", warning: $hddWarningGB, critical: $hddCriticalGB)
                    Divider()
                    thresholdSection("RAM Thresholds (Available GB)", warning: $ramWarningGB, critical: $ramCriticalGB)
                }

                Divider()

                thresholdSection("CPU Thresholds (Usage %)", warning: $cpuThresholdWarning, critical: $cpuThresholdCritical)

                Divider()

                thresholdSection("TEMP Thresholds (°C, average of active CPU cores)", warning: $tempThresholdWarning, critical: $tempThresholdCritical)

                Divider()

                Text("Polling Intervals (seconds)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    intervalRow(label: "HDD:", value: $hddPollInterval)
                    intervalRow(label: "RAM:", value: $ramPollInterval)
                    intervalRow(label: "CPU:", value: $cpuPollInterval)
                    intervalRow(label: "TEMP:", value: $tempPollInterval)
                }
                .padding(.horizontal, 5)
            }
            .padding(20)
        }
        .frame(width: 420, height: 600)
        .onAppear(perform: status.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status.refresh()
        }
    }
}

// MARK: - Readings

struct CapacityReading {
    let availableGB: Double
    let totalGB: Double
    let usedPercent: Double
    var pressure: String?
}

/// Measures total CPU usage from the per-core tick counters between two samples.
final class CPUSampler {
    /// Samples closer together than this are too noisy (e.g. "Check Now" right after a tick).
    private static let minimumWindow: UInt64 = 500_000_000

    private let host = mach_host_self()
    private var previousTicks: [UInt32] = []
    private var previousTime: UInt64 = 0

    func reset() {
        previousTicks = []
    }

    /// Returns usage in percent, or nil for the first sample and for samples taken too soon.
    func sample() -> Double? {
        var cpuInfo: processor_info_array_t?
        var cpuInfoCount = mach_msg_type_number_t(0)
        var numCPUs = natural_t(0)

        let result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &cpuInfoCount)
        guard result == KERN_SUCCESS, let info = cpuInfo else { return nil }
        defer {
            let size = vm_size_t(Int(cpuInfoCount) * MemoryLayout<integer_t>.size)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let now = DispatchTime.now().uptimeNanoseconds
        let count = Int(cpuInfoCount)
        guard previousTicks.count == count else {
            previousTicks = (0..<count).map { UInt32(bitPattern: info[$0]) }
            previousTime = now
            return nil
        }
        guard now - previousTime >= Self.minimumWindow else { return nil }
        previousTime = now

        var busy: UInt64 = 0
        var total: UInt64 = 0
        for i in 0..<count {
            // Tick counters are 32-bit and wrap after ~248 days; wrapping subtraction keeps the delta right.
            let current = UInt32(bitPattern: info[i])
            let delta = UInt64(current &- previousTicks[i])
            previousTicks[i] = current
            total += delta
            if i % Int(CPU_STATE_MAX) != Int(CPU_STATE_IDLE) {
                busy += delta
            }
        }
        return total > 0 ? Double(busy) / Double(total) * 100.0 : 0
    }
}

// MARK: - Main Application Delegate
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private enum Level {
        case normal, warning, critical, unavailable
    }

    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    private static let additionalIconSpacing: CGFloat = 5
    private static let colorWarning = NSColor(srgbRed: 0.90, green: 0.65, blue: 0.0, alpha: 0.70)
    private static let colorCritical = NSColor(srgbRed: 0.85, green: 0.25, blue: 0.25, alpha: 0.70)

    private var statusItems: [Metric: NSStatusItem] = [:]
    private var timers: [Metric: Timer] = [:]
    private var rendered: [Metric: (text: String, level: Level)] = [:]
    private var settingsWindow: NSWindow?

    private var appliedSettings: SettingsSnapshot?
    private var isApplyingSettings = false
    private var settingsChangedAgain = false

    private var lastAlertTimes: [Metric: Date] = [:]

    private let host = mach_host_self()
    private let cpuSampler = CPUSampler()
    private var hddReading: CapacityReading?
    private var ramReading: CapacityReading?
    private var cpuReading: Double?

    /// SMC reads run on their own queue: the first one lists all SMC keys (~0.6 s).
    private let smcQueue = DispatchQueue(label: "com.draganov.systemmonitor.smc", qos: .utility)
    private let smcReader = SMCReader()
    private var tempReading: CPUTemperature?
    private var tempChecked = false
    private var tempReadPending = false
    /// Last averages from the SMC. The shown value is their mean, so it moves less
    /// when only the cooler efficiency cores are awake.
    private var tempHistory: [Double] = []
    private var tempSmoothed: Double?
    private static let tempSmoothingReadings = 3
    /// Critical readings in a row. One short core burst must not send an alert.
    private var tempCriticalCount = 0
    private static let tempAlertReadings = 3

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        defaults.register(defaults: defaultSettings)

        // Older versions saved all indicators as hidden when the last one was hidden,
        // which made the app quit on every launch. Recover from that state.
        if !Metric.allCases.contains(where: { defaults.bool(forKey: $0.showKey) }) {
            Metric.allCases.forEach { defaults.set(true, forKey: $0.showKey) }
        }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        applySettings()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: UserDefaults.didChangeNotification, object: nil)
    }

    // MARK: - Settings

    @objc private func settingsChanged() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.settingsChanged() }
            return
        }
        // Removing a status item writes to UserDefaults, which posts this notification again
        // while we are still applying. Run another pass afterwards instead of re-entering.
        if isApplyingSettings {
            settingsChangedAgain = true
            return
        }
        applySettings()
    }

    private func applySettings() {
        isApplyingSettings = true
        defer { isApplyingSettings = false }

        repeat {
            settingsChangedAgain = false
            let new = SettingsSnapshot.current()
            guard new != appliedSettings else { continue }
            let old = appliedSettings
            appliedSettings = new

            if old?.visible != new.visible || old?.intervals != new.intervals {
                updateStatusItems(visible: new.visible)
                restartTimers()
            }
            // Thresholds or display mode may have changed: redraw from the last readings.
            statusItems.keys.forEach(render)
        } while settingsChangedAgain
    }

    private func updateStatusItems(visible: [Metric]) {
        guard !visible.isEmpty else {
            quitApp()
            return
        }

        for metric in Metric.allCases where !visible.contains(metric) {
            if let item = statusItems.removeValue(forKey: metric) {
                NSStatusBar.system.removeStatusItem(item)
            }
            rendered[metric] = nil
        }

        for metric in visible where statusItems[metric] == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.menu = createMenu(for: metric)
            item.button?.font = Self.font
            item.button?.image = Self.icon(for: metric)
            item.button?.imagePosition = .imageLeading
            item.button?.title = metric.placeholder
            statusItems[metric] = item
            if metric == .cpu {
                cpuSampler.reset()
            }
            measure(metric)
        }
    }

    private func restartTimers() {
        timers.values.forEach { $0.invalidate() }
        timers.removeAll()

        for metric in statusItems.keys {
            let interval = max(metric.minimumPollInterval, UserDefaults.standard.double(forKey: metric.pollKey))
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                self?.measure(metric)
            }
            // Let macOS group this wake-up with other timers to save energy.
            timer.tolerance = interval * 0.1
            RunLoop.main.add(timer, forMode: .common)
            timers[metric] = timer
        }
    }

    private func createMenu(for metric: Metric) -> NSMenu {
        let menu = NSMenu()
        let items = [
            NSMenuItem(title: "Preferences", action: #selector(openSettings), keyEquivalent: ""),
            NSMenuItem(title: "Check Now", action: #selector(manualCheck), keyEquivalent: ""),
            NSMenuItem.separator(),
            NSMenuItem(title: "Hide \(metric.rawValue) Indicator", action: #selector(hideIndicator(_:)), keyEquivalent: ""),
            NSMenuItem.separator(),
            NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"),
        ]
        items[3].representedObject = metric.rawValue
        for item in items {
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func hideIndicator(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let metric = Metric(rawValue: raw) else { return }
        // Hiding the last indicator quits, but keeps it visible for the next launch.
        if statusItems.count <= 1 {
            quitApp()
            return
        }
        UserDefaults.standard.set(false, forKey: metric.showKey)
    }

    @objc private func manualCheck() {
        statusItems.keys.forEach(measure)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(self)
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 600),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: true)
            window.isReleasedWhenClosed = false
            window.title = "System Monitor Settings"
            window.contentView = NSHostingView(rootView: SettingsView(status: SystemStatus()))
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("SystemMonitorSettingsWindow")
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        // Free the SwiftUI view graph when the window closes; it is rebuilt on the next open.
        DispatchQueue.main.async {
            self.settingsWindow?.contentView = nil
            self.settingsWindow = nil
        }
    }

    // MARK: - Hardware Checks

    private func measure(_ metric: Metric) {
        switch metric {
        case .hdd:
            hddReading = readDisk()
            render(.hdd)
        case .ram:
            ramReading = readMemory()
            render(.ram)
        case .cpu:
            // nil means "no new sample yet": keep showing the last value.
            if let usage = cpuSampler.sample() {
                cpuReading = usage
                render(.cpu)
            }
        case .temp:
            readTemperature()
        }
    }

    private func readDisk() -> CapacityReading? {
        do {
            let values = try URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            guard let available = values.volumeAvailableCapacityForImportantUsage,
                  let total = values.volumeTotalCapacity, total > 0 else { return nil }
            let availableBytes = Double(available)
            let totalBytes = Double(total)
            // Decimal GB (10^9 bytes), the same unit Finder uses.
            return CapacityReading(
                availableGB: availableBytes / 1_000_000_000.0,
                totalGB: totalBytes / 1_000_000_000.0,
                usedPercent: min(100.0, max(0.0, (1.0 - availableBytes / totalBytes) * 100.0))
            )
        } catch {
            print("Disk read error: \(error)")
            return nil
        }
    }

    private func readMemory() -> CapacityReading? {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        // Same split as Activity Monitor: used = app memory (anonymous minus purgeable)
        // + wired + compressed. Everything else (free, file cache, purgeable) can be reused.
        let pageSize = Double(vm_kernel_page_size)
        let usedPages = Double(vmStats.internal_page_count) - Double(vmStats.purgeable_count)
                      + Double(vmStats.wire_count) + Double(vmStats.compressor_page_count)
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        let used = min(total, max(0, usedPages * pageSize))

        // Binary GB (2^30 bytes), the same unit Activity Monitor uses.
        let gib = 1_073_741_824.0
        return CapacityReading(
            availableGB: (total - used) / gib,
            totalGB: total / gib,
            usedPercent: used / total * 100.0,
            pressure: memoryPressure()
        )
    }

    private func memoryPressure() -> String? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return nil }
        switch level {
        case 1: return "Normal"
        case 2: return "Warning"
        case 4: return "Critical"
        default: return nil
        }
    }

    private func readTemperature() {
        guard !tempReadPending else { return }
        tempReadPending = true
        let reader = smcReader
        smcQueue.async { [weak self] in
            let temperature = reader.cpuTemperature()
            DispatchQueue.main.async {
                guard let self else { return }
                self.tempReadPending = false
                self.tempChecked = true
                self.tempReading = temperature
                if let temperature {
                    self.tempHistory.append(temperature.celsius)
                    self.tempHistory = self.tempHistory.suffix(Self.tempSmoothingReadings)
                    self.tempSmoothed = self.tempHistory.reduce(0, +) / Double(self.tempHistory.count)
                } else {
                    self.tempHistory = []
                    self.tempSmoothed = nil
                }
                let critical = self.tempSmoothed.map {
                    self.levelRising($0, warningKey: "tempThresholdWarning", criticalKey: "tempThresholdCritical", limit: 130) == .critical
                } ?? false
                self.tempCriticalCount = critical ? self.tempCriticalCount + 1 : 0
                self.render(.temp)
            }
        }
    }

    // MARK: - UI Updates

    private func render(_ metric: Metric) {
        guard let button = statusItems[metric]?.button else { return }

        var text = metric.placeholder
        var level = Level.unavailable
        var tooltip = "Waiting for the first reading"
        var alert: String?

        switch metric {
        case .hdd, .ram:
            guard let reading = metric == .hdd ? hddReading : ramReading else { break }
            let name = metric.rawValue
            if UserDefaults.standard.bool(forKey: "showUsedPercent") {
                let (warningKey, criticalKey) = metric == .hdd
                    ? ("hddPercentWarning", "hddPercentCritical")
                    : ("ramPercentWarning", "ramPercentCritical")
                text = String(format: "%.0f%%", reading.usedPercent)
                level = levelRising(reading.usedPercent, warningKey: warningKey, criticalKey: criticalKey, limit: 100)
                alert = String(format: "%@ usage has reached %.0f%%.", name, reading.usedPercent)
            } else {
                let (warningKey, criticalKey) = metric == .hdd
                    ? ("thresholdWarning", "thresholdCritical")
                    : ("ramThresholdWarning", "ramThresholdCritical")
                text = String(format: "%.1f GB", reading.availableGB)
                level = levelFalling(reading.availableGB, warningKey: warningKey, criticalKey: criticalKey)
                alert = String(format: "Your available %@ has dropped to %.1f GB remaining.", name, reading.availableGB)
            }
            tooltip = String(format: "%.1f GB available of %.1f GB (%.0f%% used)", reading.availableGB, reading.totalGB, reading.usedPercent)
            if let pressure = reading.pressure {
                tooltip += "\nMemory pressure: \(pressure)"
            }

        case .cpu:
            guard let usage = cpuReading else { break }
            text = String(format: "%.0f%%", usage)
            level = levelRising(usage, warningKey: "cpuThresholdWarning", criticalKey: "cpuThresholdCritical", limit: 100)
            alert = String(format: "CPU usage has reached %.0f%%.", usage)
            tooltip = "Total CPU usage, all cores"

        case .temp:
            guard tempChecked else { break }
            guard let temperature = tempReading, let celsius = tempSmoothed else {
                tooltip = "No CPU temperature sensor found"
                break
            }
            text = String(format: "%.0f°C", celsius)
            level = levelRising(celsius, warningKey: "tempThresholdWarning", criticalKey: "tempThresholdCritical", limit: 130)
            if tempCriticalCount >= Self.tempAlertReadings {
                alert = String(format: "CPU temperature has stayed critical for %d readings (now %.0f°C).", tempCriticalCount, celsius)
            }
            tooltip = String(format: "Average of %d active CPU core sensors, last %d readings\nNow: %.0f°C, hottest core: %.0f°C (%@)",
                             temperature.sensorCount, tempHistory.count, temperature.celsius, temperature.hottest, temperature.hottestKey)
        }

        setButtonTitle(button, metric: metric, text: text, level: level, tooltip: tooltip)
        if level == .critical, let alert {
            sendCriticalNotification(metric, message: alert)
        }
    }

    /// Higher is worse (usage %, °C).
    private func levelRising(_ value: Double, warningKey: String, criticalKey: String, limit: Double) -> Level {
        let defaults = UserDefaults.standard
        let warning = min(limit, max(0.0, defaults.double(forKey: warningKey)))
        let critical = min(limit, max(warning, defaults.double(forKey: criticalKey)))
        if value >= critical { return .critical }
        if value >= warning { return .warning }
        return .normal
    }

    /// Lower is worse (available GB).
    private func levelFalling(_ value: Double, warningKey: String, criticalKey: String) -> Level {
        let defaults = UserDefaults.standard
        let warning = max(0.0, defaults.double(forKey: warningKey))
        let critical = min(max(0.0, defaults.double(forKey: criticalKey)), warning)
        if value <= critical { return .critical }
        if value <= warning { return .warning }
        return .normal
    }

    /// Template image, so the menu bar tints it for light and dark mode.
    private static func icon(for metric: Metric) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: metric.symbolName, accessibilityDescription: metric.rawValue)?
            .withSymbolConfiguration(config) else { return nil }
        // Add space after the icon while leaving status-item margins to AppKit.
        let image = NSImage(size: NSSize(width: symbol.size.width + additionalIconSpacing,
                                        height: symbol.size.height), flipped: false) { _ in
            symbol.draw(in: NSRect(origin: .zero, size: symbol.size))
            return true
        }
        image.accessibilityDescription = metric.rawValue
        image.isTemplate = true
        return image
    }

    /// Redraws only when the text or color changed.
    private func setButtonTitle(_ button: NSStatusBarButton, metric: Metric, text: String, level: Level, tooltip: String) {
        if button.toolTip != tooltip {
            button.toolTip = tooltip
        }
        if let last = rendered[metric], last.text == text, last.level == level { return }
        rendered[metric] = (text, level)

        let color: NSColor
        switch level {
        case .normal:
            // A plain title uses the menu bar's own text color (dark or light).
            button.font = Self.font
            button.title = text
            return
        case .warning: color = Self.colorWarning
        case .critical: color = Self.colorCritical
        case .unavailable: color = .secondaryLabelColor
        }
        button.attributedTitle = NSAttributedString(string: text, attributes: [.font: Self.font, .foregroundColor: color])
    }

    private func sendCriticalNotification(_ metric: Metric, message: String) {
        let now = Date()
        if let last = lastAlertTimes[metric], now.timeIntervalSince(last) < 3600 { return }
        lastAlertTimes[metric] = now

        let content = UNMutableNotificationContent()
        content.title = "Critical \(metric.rawValue) Warning"
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
