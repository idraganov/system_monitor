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

final class GBFormatter: NumberFormatter, @unchecked Sendable {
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

func setLaunchAtLogin(_ enabled: Bool) {
    if #available(macOS 13.0, *) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Launch at login error: \(error)")
        }
    }
}

// MARK: - Settings UI
struct SettingsView: View {
    @AppStorage("thresholdWarning") private var thresholdWarning: Double = 20.0
    @AppStorage("thresholdCritical") private var thresholdCritical: Double = 5.0

    @AppStorage("ramThresholdWarning") private var ramThresholdWarning: Double = 4.0
    @AppStorage("ramThresholdCritical") private var ramThresholdCritical: Double = 1.5

    @AppStorage("cpuThresholdWarning") private var cpuThresholdWarning: Double = 80.0
    @AppStorage("cpuThresholdCritical") private var cpuThresholdCritical: Double = 95.0

    @AppStorage("tempThresholdWarning") private var tempThresholdWarning: Double = 80.0
    @AppStorage("tempThresholdCritical") private var tempThresholdCritical: Double = 95.0

    @AppStorage("showHDDIndicator") private var showHDDIndicator: Bool = true
    @AppStorage("showRAMIndicator") private var showRAMIndicator: Bool = true
    @AppStorage("showCPUIndicator") private var showCPUIndicator: Bool = true
    @AppStorage("showTempIndicator") private var showTempIndicator: Bool = true

    @AppStorage("showUsedPercent") private var showUsedPercent: Bool = false
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false

    @AppStorage("hddPollInterval") private var hddPollInterval: Double = 300.0
    @AppStorage("ramPollInterval") private var ramPollInterval: Double = 5.0
    @AppStorage("cpuPollInterval") private var cpuPollInterval: Double = 2.0
    @AppStorage("tempPollInterval") private var tempPollInterval: Double = 5.0

    private let formatter = GBFormatter()

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { newValue in
                launchAtLogin = newValue
                setLaunchAtLogin(newValue)
            }
        )
    }

    private func thresholdRow(color: Color, label: String, value: Binding<Double>) -> some View {
        HStack {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(label)
            Spacer()
            TextField("", value: value, formatter: formatter)
                .textFieldStyle(.roundedBorder)
                .frame(width: 70)
                .multilineTextAlignment(.trailing)
        }
    }

    private func intervalRow(label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("s", value: value, formatter: formatter)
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
                    Toggle("HDD", isOn: $showHDDIndicator)
                    Spacer()
                    Toggle("RAM", isOn: $showRAMIndicator)
                    Spacer()
                    Toggle("CPU", isOn: $showCPUIndicator)
                    Spacer()
                    Toggle("TEMP", isOn: $showTempIndicator)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("General")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Show used % instead of available GB", isOn: $showUsedPercent)
                    Toggle("Launch at Login", isOn: launchAtLoginBinding)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("HDD Thresholds (Available GB)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    thresholdRow(color: .yellow.opacity(0.70), label: "Warning:", value: $thresholdWarning)
                    thresholdRow(color: .red.opacity(0.70), label: "Critical:", value: $thresholdCritical)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("RAM Thresholds (Available GB)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    thresholdRow(color: .yellow.opacity(0.70), label: "Warning:", value: $ramThresholdWarning)
                    thresholdRow(color: .red.opacity(0.70), label: "Critical:", value: $ramThresholdCritical)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("CPU Thresholds (Usage %)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    thresholdRow(color: .yellow.opacity(0.70), label: "Warning:", value: $cpuThresholdWarning)
                    thresholdRow(color: .red.opacity(0.70), label: "Critical:", value: $cpuThresholdCritical)
                }
                .padding(.horizontal, 5)

                Divider()

                Text("TEMP Thresholds (°C)")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    thresholdRow(color: .yellow.opacity(0.70), label: "Warning:", value: $tempThresholdWarning)
                    thresholdRow(color: .red.opacity(0.70), label: "Critical:", value: $tempThresholdCritical)
                }
                .padding(.horizontal, 5)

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
        .frame(width: 420, height: 720)
    }
}

// MARK: - Main Application Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    var hddStatusItem: NSStatusItem?
    var ramStatusItem: NSStatusItem?
    var cpuStatusItem: NSStatusItem?
    var tempStatusItem: NSStatusItem?

    var hddTimer: Timer?
    var ramTimer: Timer?
    var cpuTimer: Timer?
    var tempTimer: Timer?

    var settingsWindow: NSWindow?

    var lastAlertTimes: [String: Date] = [:]
    var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    let smcReader = SMCReader()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [
            "thresholdWarning": 20.0,
            "thresholdCritical": 5.0,
            "ramThresholdWarning": 4.0,
            "ramThresholdCritical": 1.5,
            "cpuThresholdWarning": 80.0,
            "cpuThresholdCritical": 95.0,
            "tempThresholdWarning": 80.0,
            "tempThresholdCritical": 95.0,
            "showHDDIndicator": true,
            "showRAMIndicator": true,
            "showCPUIndicator": true,
            "showTempIndicator": true,
            "showUsedPercent": false,
            "launchAtLogin": false,
            "hddPollInterval": 300.0,
            "ramPollInterval": 5.0,
            "cpuPollInterval": 2.0,
            "tempPollInterval": 5.0
        ])

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        setupStatusItems()
        startTimers()

        checkDiskSpace()
        checkMemory()
        checkCPU()
        checkTemp()

        if #available(macOS 13.0, *) {
            let enabled = SMAppService.mainApp.status == .enabled
            UserDefaults.standard.set(enabled, forKey: "launchAtLogin")
        }

        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc func settingsChanged() {
        setupStatusItems()
        startTimers()
        checkDiskSpace()
        checkMemory()
        checkCPU()
        checkTemp()
    }

    private func updateStatusItem(_ item: inout NSStatusItem?, show: Bool, placeholder: String, type: String) {
        if show {
            if item == nil {
                item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item?.menu = createMenu(for: type)
                item?.button?.title = placeholder
            }
        } else if let existing = item {
            NSStatusBar.system.removeStatusItem(existing)
            item = nil
        }
    }

    func setupStatusItems() {
        let defaults = UserDefaults.standard
        updateStatusItem(&hddStatusItem, show: defaults.bool(forKey: "showHDDIndicator"), placeholder: "HDD: -- GB", type: "HDD")
        updateStatusItem(&ramStatusItem, show: defaults.bool(forKey: "showRAMIndicator"), placeholder: "RAM: -- GB", type: "RAM")
        updateStatusItem(&cpuStatusItem, show: defaults.bool(forKey: "showCPUIndicator"), placeholder: "CPU: --%", type: "CPU")
        updateStatusItem(&tempStatusItem, show: defaults.bool(forKey: "showTempIndicator"), placeholder: "TEMP: --°C", type: "TEMP")

        if hddStatusItem == nil && ramStatusItem == nil && cpuStatusItem == nil && tempStatusItem == nil {
            quitApp()
        }
    }

    func createMenu(for type: String) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Preferences", action: #selector(openSettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Check Now", action: #selector(manualCheck), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        let hideItem = NSMenuItem(title: "Hide \(type) Indicator", action: #selector(hideIndicator(_:)), keyEquivalent: "")
        hideItem.representedObject = type
        menu.addItem(hideItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
        return menu
    }

    @objc func hideIndicator(_ sender: NSMenuItem) {
        guard let type = sender.representedObject as? String else { return }
        UserDefaults.standard.set(false, forKey: "show\(type)Indicator")
    }

    @objc func manualCheck() {
        checkDiskSpace()
        checkMemory()
        checkCPU()
        checkTemp()
    }

    private func pollInterval(forKey key: String, minimum: Double) -> Double {
        max(minimum, UserDefaults.standard.double(forKey: key))
    }

    func startTimers() {
        hddTimer?.invalidate()
        ramTimer?.invalidate()
        cpuTimer?.invalidate()
        tempTimer?.invalidate()
        hddTimer = nil
        ramTimer = nil
        cpuTimer = nil
        tempTimer = nil

        let defaults = UserDefaults.standard

        if defaults.bool(forKey: "showHDDIndicator") {
            hddTimer = Timer.scheduledTimer(timeInterval: pollInterval(forKey: "hddPollInterval", minimum: 10.0), target: self, selector: #selector(checkDiskSpace), userInfo: nil, repeats: true)
        }
        if defaults.bool(forKey: "showRAMIndicator") {
            ramTimer = Timer.scheduledTimer(timeInterval: pollInterval(forKey: "ramPollInterval", minimum: 1.0), target: self, selector: #selector(checkMemory), userInfo: nil, repeats: true)
        }
        if defaults.bool(forKey: "showCPUIndicator") {
            cpuTimer = Timer.scheduledTimer(timeInterval: pollInterval(forKey: "cpuPollInterval", minimum: 1.0), target: self, selector: #selector(checkCPU), userInfo: nil, repeats: true)
        }
        if defaults.bool(forKey: "showTempIndicator") {
            tempTimer = Timer.scheduledTimer(timeInterval: pollInterval(forKey: "tempPollInterval", minimum: 1.0), target: self, selector: #selector(checkTemp), userInfo: nil, repeats: true)
        }
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView()
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 720),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false)
            window.center()
            window.setFrameAutosaveName("SystemTrackerSettingsWindow")
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.title = "System Tracker Settings"
            window.level = .floating
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Hardware Checks

    @objc func checkDiskSpace() {
        guard UserDefaults.standard.bool(forKey: "showHDDIndicator") else { return }

        let fileURL = URL(fileURLWithPath: "/")
        do {
            let values = try fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            let rawAvailable = Double(values.volumeAvailableCapacityForImportantUsage ?? 0)
            let rawTotal = Double(values.volumeTotalCapacity ?? 0)
            let gbAvailable = rawAvailable / 1_000_000_000.0
            var usedPercent = 0.0
            if rawTotal > 0 {
                usedPercent = min(100.0, max(0.0, (1.0 - rawAvailable / rawTotal) * 100.0))
            }

            DispatchQueue.main.async {
                self.updateCapacityUI(for: self.hddStatusItem, type: "HDD", gbAvailable: gbAvailable, usedPercent: usedPercent, warningKey: "thresholdWarning", criticalKey: "thresholdCritical")
            }
        } catch {
            print("Disk read error: \(error)")
        }
    }

    @objc func checkMemory() {
        guard UserDefaults.standard.bool(forKey: "showRAMIndicator") else { return }

        let bytesAvailable = getAvailableMemoryInBytes()
        let gbAvailable = bytesAvailable / 1_073_741_824.0 // GiB
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        var usedPercent = 0.0
        if total > 0 {
            usedPercent = min(100.0, max(0.0, (1.0 - bytesAvailable / total) * 100.0))
        }

        DispatchQueue.main.async {
            self.updateCapacityUI(for: self.ramStatusItem, type: "RAM", gbAvailable: gbAvailable, usedPercent: usedPercent, warningKey: "ramThresholdWarning", criticalKey: "ramThresholdCritical")
        }
    }

    @objc func checkCPU() {
        guard UserDefaults.standard.bool(forKey: "showCPUIndicator") else { return }

        guard let usage = getCPUUsagePercent() else { return }
        DispatchQueue.main.async {
            self.updateCPUUI(usagePercent: usage)
        }
    }

    @objc func checkTemp() {
        guard UserDefaults.standard.bool(forKey: "showTempIndicator") else { return }

        if let temp = smcReader.getCPUTemperature() {
            DispatchQueue.main.async {
                self.updateTempUI(temperature: temp)
            }
        } else {
            DispatchQueue.main.async {
                // SMC unavailable — show placeholder in gray
                if let button = self.tempStatusItem?.button {
                    let gray = NSColor.secondaryLabelColor
                    self.setButtonTitle(button, text: "TEMP: --°C", color: gray)
                }
            }
        }
    }

    func getAvailableMemoryInBytes() -> Double {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        if result == KERN_SUCCESS {
            let pageSize = Double(vm_page_size)
            let free = Double(vmStats.free_count) * pageSize
            let inactive = Double(vmStats.inactive_count) * pageSize
            let purgeable = Double(vmStats.purgeable_count) * pageSize
            return free + inactive + purgeable
        }
        return 0
    }

    func getCPUUsagePercent() -> Double? {
        var cpuInfo: processor_info_array_t?
        var cpuInfoCount = mach_msg_type_number_t(0)
        var numCPUs = natural_t(0)

        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &cpuInfoCount)
        guard result == KERN_SUCCESS, let info = cpuInfo else { return nil }

        defer {
            let size = vm_size_t(Int(cpuInfoCount) * MemoryLayout<integer_t>.size)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            user += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_USER)]))
            system += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_IDLE)]))
            nice += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_NICE)]))
        }

        guard let prev = previousCPUTicks else {
            previousCPUTicks = (user, system, idle, nice)
            return nil
        }

        let dUser = user &- prev.user
        let dSystem = system &- prev.system
        let dIdle = idle &- prev.idle
        let dNice = nice &- prev.nice
        previousCPUTicks = (user, system, idle, nice)

        let total = dUser &+ dSystem &+ dIdle &+ dNice
        guard total > 0 else { return 0 }
        return Double(dUser &+ dSystem &+ dNice) / Double(total) * 100.0
    }

    // MARK: - UI Updates

    private let colorOptimal = NSColor.white
    private let colorWarning = NSColor(srgbRed: 0.90, green: 0.65, blue: 0.0, alpha: 0.70)
    private let colorCritical = NSColor(srgbRed: 0.85, green: 0.25, blue: 0.25, alpha: 0.70)

    private func setButtonTitle(_ button: NSStatusBarButton, text: String, color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: color,
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        ]
        button.attributedTitle = NSAttributedString(string: text, attributes: attributes)
        button.image = nil
    }

    func updateCapacityUI(for statusItem: NSStatusItem?, type: String, gbAvailable: Double, usedPercent: Double, warningKey: String, criticalKey: String) {
        guard let button = statusItem?.button else { return }

        let warning = max(0.0, UserDefaults.standard.double(forKey: warningKey))
        let critical = min(max(0.0, UserDefaults.standard.double(forKey: criticalKey)), warning)

        var textColor = colorOptimal
        if gbAvailable <= critical {
            textColor = colorCritical
            sendCriticalNotification(type: type, message: String(format: "Your available %@ has dropped to %.1f GB remaining.", type, gbAvailable))
        } else if gbAvailable <= warning {
            textColor = colorWarning
        }

        let showPercent = UserDefaults.standard.bool(forKey: "showUsedPercent")
        let text = showPercent
            ? String(format: "\(type): %.0f%%", usedPercent)
            : String(format: "\(type): %.1f GB", gbAvailable)

        setButtonTitle(button, text: text, color: textColor)
    }

    func updateCPUUI(usagePercent: Double) {
        guard let button = cpuStatusItem?.button else { return }

        let warning = min(100.0, max(0.0, UserDefaults.standard.double(forKey: "cpuThresholdWarning")))
        let critical = min(100.0, max(warning, UserDefaults.standard.double(forKey: "cpuThresholdCritical")))

        var textColor = colorOptimal
        if usagePercent >= critical {
            textColor = colorCritical
            sendCriticalNotification(type: "CPU", message: String(format: "CPU usage has reached %.0f%%.", usagePercent))
        } else if usagePercent >= warning {
            textColor = colorWarning
        }

        setButtonTitle(button, text: String(format: "CPU: %.0f%%", usagePercent), color: textColor)
    }

    func updateTempUI(temperature: Double) {
        guard let button = tempStatusItem?.button else { return }

        let warning = min(130.0, max(0.0, UserDefaults.standard.double(forKey: "tempThresholdWarning")))
        let critical = min(130.0, max(warning, UserDefaults.standard.double(forKey: "tempThresholdCritical")))

        var textColor = colorOptimal
        if temperature >= critical {
            textColor = colorCritical
            sendCriticalNotification(type: "TEMP", message: String(format: "CPU temperature has reached %.0f°C.", temperature))
        } else if temperature >= warning {
            textColor = colorWarning
        }

        setButtonTitle(button, text: String(format: "TEMP: %.0f°C", temperature), color: textColor)
    }

    func sendCriticalNotification(type: String, message: String) {
        let now = Date()
        if let last = lastAlertTimes[type], now.timeIntervalSince(last) < 3600 { return }
        lastAlertTimes[type] = now

        let content = UNMutableNotificationContent()
        content.title = "Critical \(type) Warning"
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
