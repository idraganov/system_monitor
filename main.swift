import SwiftUI
import AppKit
import UserNotifications
import ServiceManagement

/// Plain AppKit start. A SwiftUI `Settings` scene would add its own empty window on Cmd+,.
@main
enum SystemMonitorApp {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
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

    var alertEnabledKey: String { "\(rawValue.lowercased())AlertEnabled" }
    /// Seconds the metric must stay critical before it sends an alert.
    var alertDelayKey: String { "\(rawValue.lowercased())AlertDelay" }

    var minimumPollInterval: Double { self == .hdd ? 10.0 : 1.0 }

    var placeholder: String {
        switch self {
        case .hdd, .ram:
            return UserDefaults.standard.bool(forKey: "showUsedPercent") ? "--%" : "-- GB"
        case .cpu: return "--%"
        case .temp: return Temperature.usesFahrenheit ? "--°F" : "--°C"
        }
    }

    var fullName: String {
        switch self {
        case .hdd: return "Storage"
        case .ram: return "Memory"
        case .cpu: return "CPU"
        case .temp: return "CPU Temperature"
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

enum DisplayMode: String, CaseIterable {
    case separate, combined, problems

    static var current: DisplayMode {
        DisplayMode(rawValue: UserDefaults.standard.string(forKey: "displayMode") ?? "") ?? .separate
    }

    var title: String {
        switch self {
        case .separate: return "Separate items"
        case .combined: return "One combined item"
        case .problems: return "Only problems"
        }
    }
}

/// Values and limits are always stored in °C. Only the display changes.
enum Temperature {
    static var usesFahrenheit: Bool { UserDefaults.standard.bool(forKey: "showFahrenheit") }

    static func toFahrenheit(_ celsius: Double) -> Double { celsius * 9 / 5 + 32 }
    static func toCelsius(_ fahrenheit: Double) -> Double { (fahrenheit - 32) * 5 / 9 }

    static func text(_ celsius: Double) -> String {
        usesFahrenheit ? String(format: "%.0f°F", toFahrenheit(celsius)) : String(format: "%.0f°C", celsius)
    }
}

private let thresholdKeys = [
    "thresholdWarning", "thresholdCritical", "hddPercentWarning", "hddPercentCritical",
    "ramThresholdWarning", "ramThresholdCritical", "ramPercentWarning", "ramPercentCritical",
    "cpuThresholdWarning", "cpuThresholdCritical", "tempThresholdWarning", "tempThresholdCritical",
]

/// The RAM limits scale with the installed memory: 4.0 / 1.5 GB on a 24 GB Mac.
private let installedRAMGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
private let defaultRAMWarningGB = (installedRAMGB / 6.0 * 10).rounded() / 10
private let defaultRAMCriticalGB = (installedRAMGB / 16.0 * 10).rounded() / 10

private let defaultSettings: [String: Any] = [
    "thresholdWarning": 20.0,
    "thresholdCritical": 5.0,
    "hddPercentWarning": 90.0,
    "hddPercentCritical": 97.0,
    "ramThresholdWarning": defaultRAMWarningGB,
    "ramThresholdCritical": defaultRAMCriticalGB,
    "ramPercentWarning": 85.0,
    "ramPercentCritical": 95.0,
    "cpuThresholdWarning": 80.0,
    "cpuThresholdCritical": 95.0,
    "tempThresholdWarning": 80.0,
    "tempThresholdCritical": 90.0,
    "showHDDIndicator": true,
    "showRAMIndicator": true,
    "showCPUIndicator": true,
    "showTempIndicator": true,
    "showUsedPercent": false,
    "hddPollInterval": 300.0,
    "ramPollInterval": 5.0,
    "cpuPollInterval": 2.0,
    "tempPollInterval": 5.0,
    "displayMode": DisplayMode.separate.rawValue,
    "showFahrenheit": false,
    "hddAlertEnabled": true, "ramAlertEnabled": true, "cpuAlertEnabled": true, "tempAlertEnabled": true,
    "hddAlertDelay": 0.0, "ramAlertDelay": 10.0, "cpuAlertDelay": 30.0, "tempAlertDelay": 30.0,
]

/// The settings that change what the menu bar shows. Compared on every UserDefaults change,
/// so unrelated writes (window frames, status item positions) do nothing.
private struct SettingsSnapshot: Equatable {
    var visible: [Metric]
    var intervals: [Double]
    var thresholds: [Double]
    var showUsedPercent: Bool
    var showFahrenheit: Bool
    var mode: DisplayMode

    static func current() -> SettingsSnapshot {
        let defaults = UserDefaults.standard
        return SettingsSnapshot(
            visible: Metric.allCases.filter { defaults.bool(forKey: $0.showKey) },
            intervals: Metric.allCases.map { defaults.double(forKey: $0.pollKey) },
            thresholds: thresholdKeys.map { defaults.double(forKey: $0) },
            showUsedPercent: defaults.bool(forKey: "showUsedPercent"),
            showFahrenheit: Temperature.usesFahrenheit,
            mode: .current
        )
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

    @AppStorage("ramThresholdWarning") private var ramWarningGB: Double = defaultRAMWarningGB
    @AppStorage("ramThresholdCritical") private var ramCriticalGB: Double = defaultRAMCriticalGB
    @AppStorage("ramPercentWarning") private var ramWarningPercent: Double = 85.0
    @AppStorage("ramPercentCritical") private var ramCriticalPercent: Double = 95.0

    @AppStorage("cpuThresholdWarning") private var cpuThresholdWarning: Double = 80.0
    @AppStorage("cpuThresholdCritical") private var cpuThresholdCritical: Double = 95.0

    @AppStorage("tempThresholdWarning") private var tempThresholdWarning: Double = 80.0
    @AppStorage("tempThresholdCritical") private var tempThresholdCritical: Double = 90.0

    @AppStorage("showHDDIndicator") private var showHDDIndicator: Bool = true
    @AppStorage("showRAMIndicator") private var showRAMIndicator: Bool = true
    @AppStorage("showCPUIndicator") private var showCPUIndicator: Bool = true
    @AppStorage("showTempIndicator") private var showTempIndicator: Bool = true

    @AppStorage("showUsedPercent") private var showUsedPercent: Bool = false

    @AppStorage("hddPollInterval") private var hddPollInterval: Double = 300.0
    @AppStorage("ramPollInterval") private var ramPollInterval: Double = 5.0
    @AppStorage("cpuPollInterval") private var cpuPollInterval: Double = 2.0
    @AppStorage("tempPollInterval") private var tempPollInterval: Double = 5.0

    @AppStorage("displayMode") private var displayMode: DisplayMode = .separate
    @AppStorage("showFahrenheit") private var showFahrenheit: Bool = false

    @AppStorage("hddAlertEnabled") private var hddAlertEnabled: Bool = true
    @AppStorage("ramAlertEnabled") private var ramAlertEnabled: Bool = true
    @AppStorage("cpuAlertEnabled") private var cpuAlertEnabled: Bool = true
    @AppStorage("tempAlertEnabled") private var tempAlertEnabled: Bool = true
    @AppStorage("hddAlertDelay") private var hddAlertDelay: Double = 0
    @AppStorage("ramAlertDelay") private var ramAlertDelay: Double = 10
    @AppStorage("cpuAlertDelay") private var cpuAlertDelay: Double = 30
    @AppStorage("tempAlertDelay") private var tempAlertDelay: Double = 30

    @State private var isConfirmingReset = false

    @ObservedObject var status: SystemStatus

    private static let ramNote = "Little available memory is normal on macOS. RAM becomes critical only when macOS also reports memory pressure."
    private static let tempNote = "TEMP is also critical when macOS reports serious heat."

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

    private func thresholdRow(color: NSColor, label: String, title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Circle().fill(Color(nsColor: color)).frame(width: 10, height: 10)
            Text(label)
            Spacer()
            NumberField(value: value, range: range, label: "\(title), \(label)")
                .frame(width: 70)
        }
    }

    /// `lowIsBad`: available GB, where the critical limit must be below the warning limit.
    private func thresholdSection(_ title: String, warning: Binding<Double>, critical: Binding<Double>,
                                  range: ClosedRange<Double>, lowIsBad: Bool = false, note: String? = nil) -> some View {
        let isInverted = lowIsBad ? critical.wrappedValue > warning.wrappedValue : critical.wrappedValue < warning.wrappedValue
        return VStack(alignment: .leading, spacing: 15) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                thresholdRow(color: LevelColor.warning, label: "Warning:", title: title, value: warning, range: range)
                thresholdRow(color: LevelColor.critical, label: "Critical:", title: title, value: critical, range: range)
                if isInverted {
                    Text("Critical should be \(lowIsBad ? "below" : "above") Warning. Until you change it, both use \(NumberField.string(warning.wrappedValue)).")
                        .font(.caption)
                        .foregroundColor(Color(nsColor: LevelColor.critical))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 5)
        }
    }

    private func intervalRow(_ metric: Metric, value: Binding<Double>) -> some View {
        HStack {
            Text("\(metric.rawValue):")
            Spacer()
            NumberField(value: value, range: metric.minimumPollInterval...86_400, label: "\(metric.rawValue) polling interval")
                .frame(width: 70)
        }
    }

    private func alertRow(_ metric: Metric, isOn: Binding<Bool>, delay: Binding<Double>) -> some View {
        HStack {
            Toggle(metric.rawValue, isOn: isOn)
            Spacer()
            Text("after")
                .foregroundColor(.secondary)
            NumberField(value: delay, range: 0...3600, label: "\(metric.rawValue) alert delay in seconds")
                .frame(width: 70)
                .disabled(!isOn.wrappedValue)
            Text("s")
                .foregroundColor(.secondary)
        }
    }

    /// Shows a stored °C limit in the selected unit.
    private func temperatureBinding(_ celsius: Binding<Double>) -> Binding<Double> {
        guard showFahrenheit else { return celsius }
        return Binding(
            get: { Temperature.toFahrenheit(celsius.wrappedValue) },
            set: { celsius.wrappedValue = Temperature.toCelsius($0) }
        )
    }

    private func resetToDefaults() {
        NSApp.keyWindow?.makeFirstResponder(nil)
        defaultSettings.keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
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
                    Picker("Menu bar:", selection: $displayMode) {
                        ForEach(DisplayMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if displayMode == .problems {
                        Text("Shows one small icon. A value appears only when it is past its Warning limit.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Toggle("Show temperature in °F", isOn: $showFahrenheit)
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
                    thresholdSection("HDD Thresholds (Used %)", warning: $hddWarningPercent, critical: $hddCriticalPercent, range: 0...100)
                    Divider()
                    thresholdSection("RAM Thresholds (Used %)", warning: $ramWarningPercent, critical: $ramCriticalPercent, range: 0...100, note: Self.ramNote)
                } else {
                    thresholdSection("HDD Thresholds (Available GB)", warning: $hddWarningGB, critical: $hddCriticalGB, range: 0...100_000, lowIsBad: true)
                    Divider()
                    thresholdSection("RAM Thresholds (Available GB)", warning: $ramWarningGB, critical: $ramCriticalGB, range: 0...installedRAMGB, lowIsBad: true, note: Self.ramNote)
                }

                Divider()

                thresholdSection("CPU Thresholds (Usage %)", warning: $cpuThresholdWarning, critical: $cpuThresholdCritical, range: 0...100)

                Divider()

                thresholdSection("TEMP Thresholds (\(showFahrenheit ? "°F" : "°C"), average of active CPU cores)",
                                 warning: temperatureBinding($tempThresholdWarning), critical: temperatureBinding($tempThresholdCritical),
                                 range: showFahrenheit ? 32...266 : 0...130, note: Self.tempNote)

                Divider()

                Text("Alerts")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    alertRow(.hdd, isOn: $hddAlertEnabled, delay: $hddAlertDelay)
                    alertRow(.ram, isOn: $ramAlertEnabled, delay: $ramAlertDelay)
                    alertRow(.cpu, isOn: $cpuAlertEnabled, delay: $cpuAlertDelay)
                    alertRow(.temp, isOn: $tempAlertEnabled, delay: $tempAlertDelay)
                    Text("Sends one notification when a value stays Critical for this time. To pause all alerts, use Snooze Alerts in the menu.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("Polling Intervals (seconds)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    intervalRow(.hdd, value: $hddPollInterval)
                    intervalRow(.ram, value: $ramPollInterval)
                    intervalRow(.cpu, value: $cpuPollInterval)
                    intervalRow(.temp, value: $tempPollInterval)
                }
                .padding(.horizontal, 5)

                Divider()

                Button("Reset to Defaults…") { isConfirmingReset = true }
                    .confirmationDialog("Reset all settings to their defaults?", isPresented: $isConfirmingReset) {
                        Button("Reset", role: .destructive, action: resetToDefaults)
                    } message: {
                        Text("Limits, alerts, intervals and display options change back. Launch at Login does not change.")
                    }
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
    var pressure: MemoryPressure?
    var swapUsedGB: Double?
}

/// `kern.memorystatus_vm_pressure_level`, the state behind the color in Activity Monitor.
enum MemoryPressure: Int32 {
    case normal = 1, warning = 2, critical = 4

    var name: String {
        switch self {
        case .normal: return "Normal"
        case .warning: return "Warning"
        case .critical: return "Critical"
        }
    }
}

enum Level: Int {
    case unavailable, normal, warning, critical
}

/// Solid colors with enough contrast (4.5:1 or more) on light and dark menu bars.
enum LevelColor {
    static let warning = dynamic(light: NSColor(srgbRed: 0.52, green: 0.32, blue: 0.0, alpha: 1),
                                 dark: NSColor(srgbRed: 1.0, green: 0.80, blue: 0.25, alpha: 1))
    static let critical = dynamic(light: NSColor(srgbRed: 0.72, green: 0.08, blue: 0.08, alpha: 1),
                                  dark: NSColor(srgbRed: 1.0, green: 0.55, blue: 0.50, alpha: 1))

    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
                .map { $0 == .darkAqua || $0 == .vibrantDark } == true ? dark : light
        }
    }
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
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    private static let additionalIconSpacing: CGFloat = 5

    /// The metrics that are measured and shown, in any display mode.
    private var activeMetrics: Set<Metric> = []
    private var sortedMetrics: [Metric] { Metric.allCases.filter(activeMetrics.contains) }
    /// One item per metric (`DisplayMode.separate`).
    private var statusItems: [Metric: NSStatusItem] = [:]
    /// The only item in the other display modes.
    private var combinedItem: NSStatusItem?
    private var renderedCombined = ""
    /// "Only problems" keeps a value visible for a short time after it is back to normal, so it does not flicker.
    private var problemVisibleUntil: [Metric: TimeInterval] = [:]
    private static let problemHoldTime: TimeInterval = 30

    private var history: [Metric: MetricHistory] = [:]
    private let diskLog = DiskLog(url: DiskLog.defaultURL())

    private var openPanel: (view: MenuPanelView, metric: Metric?)?
    private var processTimer: Timer?
    private var topCPU: [ProcessUsage]?
    private var topMemory: [ProcessUsage]?
    private var timers: [Metric: Timer] = [:]
    private var rendered: [Metric: (text: String, level: Level)] = [:]
    private var settingsWindow: NSWindow?

    private var appliedSettings: SettingsSnapshot?
    private var isApplyingSettings = false
    private var settingsChangedAgain = false

    private var alertTrackers: [Metric: AlertTracker] = [:]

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

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        defaults.register(defaults: defaultSettings)

        // Older versions saved all indicators as hidden when the last one was hidden,
        // which made the app quit on every launch. Recover from that state.
        if !Metric.allCases.contains(where: { defaults.bool(forKey: $0.showKey) }) {
            Metric.allCases.forEach { defaults.set(true, forKey: $0.showKey) }
        }

        NSApp.mainMenu = makeMainMenu()

        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        applySettings()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: UserDefaults.didChangeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        settingsWindow?.makeFirstResponder(nil)   // save a number that is still being edited
    }

    /// Values from before sleep are old, and the HDD timer could need 5 more minutes.
    @objc private func didWake() {
        cpuSampler.reset()
        tempHistory = []
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            self.sortedMetrics.forEach(self.measure)
        }
    }

    /// Not visible (the app has no Dock icon), but it gives the settings window its keyboard shortcuts.
    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Preferences", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit", action: #selector(quitApp), keyEquivalent: "q").target = self

        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let main = NSMenu()
        for submenu in [appMenu, editMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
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

            if old?.visible != new.visible || old?.intervals != new.intervals || old?.mode != new.mode {
                updateStatusItems(visible: new.visible, mode: new.mode)
                restartTimers()
            }
            // Thresholds or display mode may have changed: redraw from the last readings.
            sortedMetrics.forEach(render)
        } while settingsChangedAgain
    }

    private func updateStatusItems(visible: [Metric], mode: DisplayMode) {
        guard !visible.isEmpty else {
            quitApp()
            return
        }

        for metric in Metric.allCases where !visible.contains(metric) {
            clearReading(metric)
        }
        let added = visible.filter { !activeMetrics.contains($0) }
        activeMetrics = Set(visible)

        for metric in Metric.allCases where mode != .separate || !visible.contains(metric) {
            if let item = statusItems.removeValue(forKey: metric) {
                NSStatusBar.system.removeStatusItem(item)
            }
            rendered[metric] = nil
        }

        if mode == .separate {
            if let item = combinedItem {
                combinedItem = nil
                NSStatusBar.system.removeStatusItem(item)
            }
            for metric in visible where statusItems[metric] == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.menu = createMenu(for: metric)
                item.button?.font = Self.font
                item.button?.image = Self.icon(for: metric)
                item.button?.imagePosition = .imageLeading
                item.button?.title = metric.placeholder
                statusItems[metric] = item
            }
        } else if combinedItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.menu = createMenu(for: nil)
            item.button?.imagePosition = .imageOnly
            combinedItem = item
            renderedCombined = ""
        }
        added.forEach(measure)
    }

    /// An indicator that is shown again must not start with an old value.
    private func clearReading(_ metric: Metric) {
        alertTrackers[metric] = nil
        history[metric] = nil
        problemVisibleUntil[metric] = nil
        switch metric {
        case .hdd: hddReading = nil
        case .ram: ramReading = nil
        case .cpu:
            cpuReading = nil
            cpuSampler.reset()
        case .temp:
            tempReading = nil
            tempHistory = []
            tempSmoothed = nil
            tempChecked = false
        }
    }

    private func restartTimers() {
        timers.values.forEach { $0.invalidate() }
        timers.removeAll()

        for metric in activeMetrics {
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

    // MARK: - Menu

    /// `metric` is nil for the combined item. The content is made in `menuNeedsUpdate`.
    private final class MetricMenu: NSMenu {
        var metric: Metric?
    }

    private func createMenu(for metric: Metric?) -> NSMenu {
        let menu = MetricMenu()
        menu.metric = metric
        menu.autoenablesItems = false
        menu.delegate = self
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let menu = menu as? MetricMenu else { return }
        menu.removeAllItems()

        func add(_ title: String, _ action: Selector, key: String = "", value: Any? = nil, to target: NSMenu? = nil) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            item.representedObject = value
            (target ?? menu).addItem(item)
        }

        let panelItem = NSMenuItem()
        let panel = MenuPanelView(sections: panelSections(for: menu.metric), compact: menu.metric == nil)
        panelItem.view = panel
        menu.addItem(panelItem)

        menu.addItem(.separator())
        if menu.metric != .hdd {
            add("Open Activity Monitor", #selector(openActivityMonitor))
        }
        if menu.metric == .hdd || (menu.metric == nil && activeMetrics.contains(.hdd)) {
            add("Open Storage Settings", #selector(openStorageSettings))
        }
        add("Check Now", #selector(manualCheck))

        menu.addItem(.separator())
        if let until = snoozedUntil {
            let day = Calendar.current.isDateInToday(until) ? "" : "tomorrow, "
            let info = NSMenuItem(title: "Alerts snoozed until \(day)\(until.formatted(date: .omitted, time: .shortened))", action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
            add("Resume Alerts", #selector(resumeAlerts))
        } else {
            let choices = NSMenu()
            add("For 1 Hour", #selector(snoozeAlerts(_:)), value: Date().addingTimeInterval(3600), to: choices)
            add("For 4 Hours", #selector(snoozeAlerts(_:)), value: Date().addingTimeInterval(4 * 3600), to: choices)
            if let morning = Calendar.current.nextDate(after: Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400 - 1),
                                                       matching: DateComponents(hour: 8), matchingPolicy: .nextTime) {
                add("Until Tomorrow, \(morning.formatted(date: .omitted, time: .shortened))", #selector(snoozeAlerts(_:)), value: morning, to: choices)
            }
            let item = NSMenuItem(title: "Snooze Alerts", action: nil, keyEquivalent: "")
            item.submenu = choices
            menu.addItem(item)
        }

        menu.addItem(.separator())
        add("Preferences…", #selector(openSettings), key: ",")
        if let metric = menu.metric {
            add("Hide \(metric.rawValue) Indicator", #selector(hideIndicator(_:)), value: metric.rawValue)
        }
        add("Quit", #selector(quitApp), key: "q")
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard let menu = menu as? MetricMenu else { return }
        let metric = menu.metric
        topCPU = nil
        topMemory = nil
        if let panel = menu.items.first?.view as? MenuPanelView {
            openPanel = (panel, metric)
            refreshPanel()
        }
        fetchProcesses(for: metric)
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.fetchProcesses(for: metric) }
        RunLoop.main.add(timer, forMode: .common)
        processTimer?.invalidate()
        processTimer = timer
    }

    func menuDidClose(_ menu: NSMenu) {
        guard let menu = menu as? MetricMenu, let panel = openPanel, panel.metric == menu.metric else { return }
        processTimer?.invalidate()
        processTimer = nil
        openPanel = nil
    }

    private static func showsTopCPU(_ metric: Metric?) -> Bool { metric != .hdd && metric != .ram }
    private static func showsTopMemory(_ metric: Metric?) -> Bool { metric == nil || metric == .ram }

    private func fetchProcesses(for metric: Metric?) {
        if Self.showsTopCPU(metric) {
            TopProcesses.fetch(.cpu) { [weak self] in
                self?.topCPU = $0
                self?.refreshPanel()
            }
        }
        if Self.showsTopMemory(metric) {
            TopProcesses.fetch(.memory) { [weak self] in
                self?.topMemory = $0
                self?.refreshPanel()
            }
        }
    }

    private func refreshPanel() {
        guard let panel = openPanel else { return }
        panel.view.show(panelSections(for: panel.metric), compact: panel.metric == nil)
    }

    private func panelSections(for metric: Metric?) -> [PanelSection] {
        var sections = (metric.map { [$0] } ?? sortedMetrics).map { panelSection(for: $0, detailed: metric != nil) }
        if Self.showsTopCPU(metric) {
            sections.append(processSection("Top CPU", topCPU, caption: metric == nil ? nil : "100% is one full core"))
        }
        if Self.showsTopMemory(metric) {
            sections.append(processSection("Top Memory", topMemory, caption: nil))
        }
        return sections
    }

    /// Always the same number of rows, so the menu does not change its height.
    private func processSection(_ title: String, _ processes: [ProcessUsage]?, caption: String?) -> PanelSection {
        var rows = (processes ?? []).map { ($0.name, $0.value) }
        if rows.isEmpty {
            rows.append((processes == nil ? "Measuring…" : "Not available", ""))
        }
        while rows.count < TopProcesses.count { rows.append((" ", "")) }
        return PanelSection(title: title, rows: rows, caption: caption)
    }

    private func panelSection(for metric: Metric, detailed: Bool) -> PanelSection {
        let display = makeDisplay(for: metric)
        var section = PanelSection(title: metric.fullName, value: display.text, level: display.level)
        section.graph = graph(for: metric)
        guard detailed else { return section }

        if let first = section.graph?.points.first?.time {
            section.caption = Self.spanText(Date().timeIntervalSince1970 - first)
        }
        switch metric {
        case .hdd:
            guard let reading = hddReading else { break }
            section.rows = [("Available", String(format: "%.1f GB of %.1f GB", reading.availableGB, reading.totalGB)),
                            ("Used", String(format: "%.0f%%", reading.usedPercent))]
                + diskLog.trend(availableGB: reading.availableGB, now: Date().timeIntervalSince1970)
        case .ram:
            guard let reading = ramReading else { break }
            section.rows = [("Available", String(format: "%.1f GB of %.1f GB", reading.availableGB, reading.totalGB)),
                            ("Used", String(format: "%.0f%%", reading.usedPercent)),
                            ("Memory pressure", reading.pressure?.name ?? "Unknown"),
                            ("Swap used", reading.swapUsedGB.map { String(format: "%.1f GB", $0) } ?? "Unknown")]
        case .cpu:
            var load = [0.0, 0.0, 0.0]
            getloadavg(&load, 3)
            section.rows = [("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)"),
                            ("Load average (1, 5, 15 min)", String(format: "%.1f  %.1f  %.1f", load[0], load[1], load[2]))]
        case .temp:
            guard let temperature = tempReading else { break }
            section.rows = [("Hottest sensor", Temperature.text(temperature.hottest)),
                            ("macOS thermal state", Self.thermalStateName)]
        }
        return section
    }

    private static var thermalStateName: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Normal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private static func spanText(_ seconds: TimeInterval) -> String {
        if seconds < 5400 { return "Last \(max(1, Int((seconds / 60).rounded()))) min" }
        if seconds < 2 * 86_400 { return "Last \(Int((seconds / 3600).rounded())) h" }
        return "Last \(Int((seconds / 86_400).rounded())) days"
    }

    private func graph(for metric: Metric) -> GraphData {
        let interval = UserDefaults.standard.double(forKey: metric.pollKey)
        let points = history[metric]?.points ?? []
        switch metric {
        case .hdd:
            // The last 7 days from the hourly log, plus the current value.
            let now = Date().timeIntervalSince1970
            var week = diskLog.points.filter { $0.time > now - 7 * 86_400 }
            if let reading = hddReading { week.append(HistoryPoint(time: now, value: reading.availableGB)) }
            let low = week.map(\.value).min() ?? 0, high = week.map(\.value).max() ?? 1
            let padding = max(1, (high - low) * 0.15)   // at least 1 GB, so noise does not look like a big change
            return GraphData(points: week, range: (low - padding)...(high + padding), maximumGap: .infinity)
        case .ram, .cpu:
            return GraphData(points: points, range: 0...100, maximumGap: max(60, interval * 3))
        case .temp:
            return GraphData(points: points, range: 30...110, maximumGap: max(60, interval * 3))
        }
    }

    @objc private func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    @objc private func openStorageSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Snooze

    private var snoozedUntil: Date? {
        let until = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "alertsSnoozedUntil"))
        return until > Date() ? until : nil
    }

    @objc private func snoozeAlerts(_ sender: NSMenuItem) {
        guard let until = sender.representedObject as? Date else { return }
        UserDefaults.standard.set(until.timeIntervalSince1970, forKey: "alertsSnoozedUntil")
    }

    @objc private func resumeAlerts() {
        UserDefaults.standard.removeObject(forKey: "alertsSnoozedUntil")
    }

    @objc private func hideIndicator(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let metric = Metric(rawValue: raw) else { return }
        // Hiding the last indicator quits, but keeps it visible for the next launch.
        if activeMetrics.count <= 1 {
            quitApp()
            return
        }
        UserDefaults.standard.set(false, forKey: metric.showKey)
    }

    @objc private func manualCheck() {
        sortedMetrics.forEach(measure)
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
        settingsWindow?.makeFirstResponder(nil)   // save a number that is still being edited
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
            if let reading = hddReading {
                diskLog.record(reading.availableGB, at: Date().timeIntervalSince1970)
            }
            update(.hdd)
        case .ram:
            ramReading = readMemory()
            addToHistory(.ram, ramReading?.usedPercent)
            update(.ram)
        case .cpu:
            // nil means "no new sample yet": keep showing the last value.
            if let usage = cpuSampler.sample() {
                cpuReading = usage
                addToHistory(.cpu, usage)
                update(.cpu)
            }
        case .temp:
            readTemperature()
        }
    }

    private func addToHistory(_ metric: Metric, _ value: Double?) {
        guard let value else { return }
        history[metric, default: MetricHistory()].add(value, at: Date().timeIntervalSince1970)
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
            pressure: memoryPressure(),
            swapUsedGB: swapUsedGB()
        )
    }

    private func memoryPressure() -> MemoryPressure? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return nil }
        return MemoryPressure(rawValue: level)
    }

    private func swapUsedGB() -> Double? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return Double(usage.xsu_used) / 1_073_741_824.0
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
                guard self.activeMetrics.contains(.temp) else { return }   // hidden during the read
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
                self.addToHistory(.temp, temperature?.celsius)
                self.update(.temp)
            }
        }
    }

    // MARK: - UI Updates

    private struct Display {
        var text: String
        var level = Level.unavailable
        var tooltip = "Waiting for the first reading"
        var alert = ""
    }

    /// After a new reading: redraw, then check for an alert. A settings change only redraws.
    private func update(_ metric: Metric) {
        let display = makeDisplay(for: metric)
        if display.level == .warning || display.level == .critical {
            problemVisibleUntil[metric] = ProcessInfo.processInfo.systemUptime + Self.problemHoldTime
        }
        render(metric, display)
        checkAlert(metric, display)
        refreshPanel()
    }

    private func render(_ metric: Metric) {
        render(metric, makeDisplay(for: metric))
    }

    private func render(_ metric: Metric, _ display: Display) {
        if combinedItem != nil {
            renderCombined()
            return
        }
        guard let button = statusItems[metric]?.button else { return }
        setButtonTitle(button, metric: metric, text: display.text, level: display.level, tooltip: display.tooltip)
    }

    /// Draws all values (or only the problems) into one image, which is narrower than separate items.
    private func renderCombined() {
        guard let button = combinedItem?.button else { return }
        let now = ProcessInfo.processInfo.systemUptime
        var parts: [(metric: Metric, display: Display)] = sortedMetrics.map { ($0, makeDisplay(for: $0)) }
        let tooltip = parts.map { "\($0.metric.fullName): \($0.display.text)" }.joined(separator: "\n")
        if button.toolTip != tooltip { button.toolTip = tooltip }
        if DisplayMode.current == .problems {
            parts = parts.filter {
                $0.display.level == .warning || $0.display.level == .critical || now < problemVisibleUntil[$0.metric] ?? 0
            }
        }

        let key = "items " + parts.map { "\($0.metric.rawValue) \($0.display.text) \($0.display.level)" }.joined(separator: ",")
        guard key != renderedCombined else { return }
        renderedCombined = key
        button.setAccessibilityLabel(parts.isEmpty ? "System Monitor, no problems" : parts.map { part in
            let state = part.display.level == .warning ? ", warning" : part.display.level == .critical ? ", critical" : ""
            return "\(part.metric.fullName) \(part.display.text)\(state)"
        }.joined(separator: "; "))

        if parts.isEmpty {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            button.image = NSImage(systemSymbolName: "gauge.medium", accessibilityDescription: "System Monitor")?.withSymbolConfiguration(config)
        } else {
            button.image = Self.combinedImage(parts.map { ($0.metric, $0.display.text.replacingOccurrences(of: " GB", with: "G"), $0.display.level) })
        }
    }

    private static func combinedImage(_ parts: [(metric: Metric, text: String, level: Level)]) -> NSImage {
        let gap: CGFloat = 9
        let isColored = parts.contains { $0.level == .warning || $0.level == .critical }
        let cells = parts.map { part -> (icon: NSImage?, text: NSAttributedString, size: NSSize, color: NSColor) in
            let color: NSColor
            switch part.level {
            case .warning: color = LevelColor.warning
            case .critical: color = LevelColor.critical
            case .normal, .unavailable: color = isColored ? .labelColor : .black
            }
            let text = NSAttributedString(string: part.text, attributes: [.font: font, .foregroundColor: color])
            return (icon(for: part.metric, level: part.level), text, text.size(), color)
        }
        let widths = cells.map { ceil(($0.icon?.size.width ?? 0) + $0.size.width) }
        let height: CGFloat = 18
        let image = NSImage(size: NSSize(width: widths.reduce(0, +) + gap * CGFloat(cells.count - 1), height: height), flipped: false) { _ in
            var x: CGFloat = 0
            for (cell, width) in zip(cells, widths) {
                if let icon = cell.icon, let context = NSGraphicsContext.current?.cgContext {
                    let rect = NSRect(x: x, y: (height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height)
                    // The layer keeps the tint on the icon and off the menu bar behind it.
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    icon.draw(in: rect)
                    cell.color.set()
                    rect.fill(using: .sourceAtop)
                    context.endTransparencyLayer()
                }
                cell.text.draw(at: NSPoint(x: x + (cell.icon?.size.width ?? 0), y: (height - cell.size.height) / 2))
                x += width + gap
            }
            return true
        }
        // Without problems the menu bar tints the image itself. With problems it is drawn again for
        // each appearance, so the colors fit light and dark menu bars.
        image.isTemplate = !isColored
        image.cacheMode = .never
        return image
    }

    private func makeDisplay(for metric: Metric) -> Display {
        var display = Display(text: metric.placeholder)

        switch metric {
        case .hdd, .ram:
            guard let reading = metric == .hdd ? hddReading : ramReading else { break }
            let name = metric.rawValue
            if UserDefaults.standard.bool(forKey: "showUsedPercent") {
                let (warningKey, criticalKey) = metric == .hdd
                    ? ("hddPercentWarning", "hddPercentCritical")
                    : ("ramPercentWarning", "ramPercentCritical")
                display.text = String(format: "%.0f%%", reading.usedPercent)
                display.level = levelRising(reading.usedPercent, warningKey: warningKey, criticalKey: criticalKey, limit: 100)
                display.alert = String(format: "%@ usage has reached %.0f%%.", name, reading.usedPercent)
            } else {
                let (warningKey, criticalKey) = metric == .hdd
                    ? ("thresholdWarning", "thresholdCritical")
                    : ("ramThresholdWarning", "ramThresholdCritical")
                display.text = String(format: "%.1f GB", reading.availableGB)
                display.level = levelFalling(reading.availableGB, warningKey: warningKey, criticalKey: criticalKey)
                display.alert = String(format: "Your available %@ has dropped to %.1f GB remaining.", name, reading.availableGB)
            }
            display.tooltip = String(format: "%.1f GB available of %.1f GB (%.0f%% used)", reading.availableGB, reading.totalGB, reading.usedPercent)
            if let pressure = reading.pressure {
                display.level = Self.memoryLevel(display.level, pressure: pressure)
                display.alert += " Memory pressure: \(pressure.name)."
                display.tooltip += "\nMemory pressure: \(pressure.name)"
            }

        case .cpu:
            guard let usage = cpuReading else { break }
            display.text = String(format: "%.0f%%", usage)
            display.level = levelRising(usage, warningKey: "cpuThresholdWarning", criticalKey: "cpuThresholdCritical", limit: 100)
            display.alert = String(format: "CPU usage has stayed critical (now %.0f%%).", usage)
            display.tooltip = "Total CPU usage, all cores"

        case .temp:
            guard tempChecked else { break }
            guard let temperature = tempReading, let celsius = tempSmoothed else {
                display.tooltip = "No CPU temperature sensor found"
                break
            }
            display.text = Temperature.text(celsius)
            display.level = levelRising(celsius, warningKey: "tempThresholdWarning", criticalKey: "tempThresholdCritical", limit: 130)
            display.alert = "CPU temperature has stayed critical (now \(Temperature.text(celsius)))."
            display.tooltip = "Average of \(temperature.sensorCount) active CPU sensors, last \(tempHistory.count) readings\n"
                + "Now: \(Temperature.text(temperature.celsius)), hottest sensor: \(Temperature.text(temperature.hottest)) (\(temperature.hottestKey))"
            let thermalState = ProcessInfo.processInfo.thermalState
            if thermalState == .serious || thermalState == .critical {
                display.level = .critical
                display.alert = "macOS reports serious heat and may slow down your Mac (CPU now \(Temperature.text(celsius)))."
                display.tooltip += "\nmacOS reports serious heat"
            }
        }
        return display
    }

    /// Low available memory alone is normal on macOS, so it gives a warning at most.
    /// It is critical only together with memory pressure, or when macOS itself reports critical pressure.
    private static func memoryLevel(_ level: Level, pressure: MemoryPressure) -> Level {
        switch pressure {
        case .normal: return level == .critical ? .warning : level
        case .warning: return level == .critical ? .critical : .warning
        case .critical: return .critical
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
    /// Warning and critical add a triangle, so the state does not depend on color alone.
    private static func icon(for metric: Metric, level: Level = .normal) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: metric.symbolName, accessibilityDescription: metric.rawValue)?
            .withSymbolConfiguration(config) else { return nil }
        var badge: NSImage?
        if level == .warning || level == .critical {
            badge = NSImage(systemSymbolName: level == .critical ? "exclamationmark.triangle.fill" : "exclamationmark.triangle",
                            accessibilityDescription: nil)?.withSymbolConfiguration(config)
        }
        // Add space after the icon while leaving status-item margins to AppKit.
        let badgeWidth = badge.map { $0.size.width + 3 } ?? 0
        let height = max(symbol.size.height, badge?.size.height ?? 0)
        let image = NSImage(size: NSSize(width: symbol.size.width + badgeWidth + additionalIconSpacing, height: height), flipped: false) { _ in
            symbol.draw(in: NSRect(origin: NSPoint(x: 0, y: (height - symbol.size.height) / 2), size: symbol.size))
            if let badge {
                badge.draw(in: NSRect(origin: NSPoint(x: symbol.size.width + 3, y: (height - badge.size.height) / 2), size: badge.size))
            }
            return true
        }
        switch level {
        case .warning: image.accessibilityDescription = "\(metric.rawValue), warning"
        case .critical: image.accessibilityDescription = "\(metric.rawValue), critical"
        case .normal, .unavailable: image.accessibilityDescription = metric.rawValue
        }
        image.isTemplate = true
        return image
    }

    /// Redraws only when the text or color changed.
    private func setButtonTitle(_ button: NSStatusBarButton, metric: Metric, text: String, level: Level, tooltip: String) {
        if button.toolTip != tooltip {
            button.toolTip = tooltip
        }
        if let last = rendered[metric], last.text == text, last.level == level { return }
        if rendered[metric]?.level != level {
            button.image = Self.icon(for: metric, level: level)
        }
        rendered[metric] = (text, level)

        let color: NSColor
        switch level {
        case .normal:
            // A plain title uses the menu bar's own text color (dark or light).
            button.font = Self.font
            button.title = text
            return
        case .warning: color = LevelColor.warning
        case .critical: color = LevelColor.critical
        case .unavailable: color = .secondaryLabelColor
        }
        button.attributedTitle = NSAttributedString(string: text, attributes: [.font: Self.font, .foregroundColor: color])
    }

    // MARK: - Alerts

    private func checkAlert(_ metric: Metric, _ display: Display) {
        let now = ProcessInfo.processInfo.systemUptime
        let shouldSend = alertTrackers[metric, default: AlertTracker()]
            .update(isCritical: display.level == .critical, now: now, sustain: UserDefaults.standard.double(forKey: metric.alertDelayKey))
        // While alerts are off or snoozed nothing is marked as sent: a problem that is still there alerts afterwards.
        if shouldSend, UserDefaults.standard.bool(forKey: metric.alertEnabledKey), snoozedUntil == nil {
            alertTrackers[metric]?.markSent()
            sendCriticalNotification(metric, message: display.alert)
        }
    }

    private func sendCriticalNotification(_ metric: Metric, message: String) {
        let content = UNMutableNotificationContent()
        content.title = "Critical \(metric.rawValue) Warning"
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            guard let error else { return }
            print("Notification error: \(error)")
            DispatchQueue.main.async {
                self?.alertTrackers[metric]?.markFailed(now: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    /// Without this, macOS hides our alerts while the settings window is active.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
