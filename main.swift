import SwiftUI
import AppKit
import UserNotifications

@main
struct HDDTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class GBFormatter: NumberFormatter {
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

// MARK: - Settings UI
struct SettingsView: View {
    @AppStorage("thresholdWarning") private var thresholdWarning: Double = 20.0
    @AppStorage("thresholdCritical") private var thresholdCritical: Double = 5.0
    
    @AppStorage("ramThresholdWarning") private var ramThresholdWarning: Double = 4.0
    @AppStorage("ramThresholdCritical") private var ramThresholdCritical: Double = 1.5
    
    @AppStorage("showHDDIndicator") private var showHDDIndicator: Bool = true
    @AppStorage("showRAMIndicator") private var showRAMIndicator: Bool = true

    private let formatter = GBFormatter()

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            
            // Visibility Toggles
            Text("Active Indicators")
                .font(.headline)
            HStack {
                Toggle("Show HDD", isOn: $showHDDIndicator)
                Spacer()
                Toggle("Show RAM", isOn: $showRAMIndicator)
            }
            .padding(.horizontal, 5)
            
            Divider()
            
            // HDD Settings
            Text("HDD Thresholds (Available GB)")
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle().fill(Color.yellow).frame(width: 10, height: 10)
                    Text("Warning:")
                    Spacer()
                    TextField("GB", value: $thresholdWarning, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Circle().fill(Color.red).frame(width: 10, height: 10)
                    Text("Critical:")
                    Spacer()
                    TextField("GB", value: $thresholdCritical, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(.horizontal, 5)
            
            Divider()
            
            // RAM Settings
            Text("RAM Thresholds (Available GB)")
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle().fill(Color.yellow).frame(width: 10, height: 10)
                    Text("Warning:")
                    Spacer()
                    TextField("GB", value: $ramThresholdWarning, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Circle().fill(Color.red).frame(width: 10, height: 10)
                    Text("Critical:")
                    Spacer()
                    TextField("GB", value: $ramThresholdCritical, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(.horizontal, 5)
            
        }
        .padding(20)
        .frame(width: 420, height: 420)
    }
}

// MARK: - Main Application Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    var hddStatusItem: NSStatusItem?
    var ramStatusItem: NSStatusItem?
    
    var hddTimer: Timer?
    var ramTimer: Timer?
    
    var settingsWindow: NSWindow?
    
    var lastAlertTimeHDD: Date?
    var lastAlertTimeRAM: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: "showHDDIndicator")
        UserDefaults.standard.set(true, forKey: "showRAMIndicator")
        
        UserDefaults.standard.register(defaults: [
            "thresholdWarning": 20.0,
            "thresholdCritical": 5.0,
            "ramThresholdWarning": 4.0, // Proposed default based on 24GB total RAM
            "ramThresholdCritical": 1.5,
            "showHDDIndicator": true,
            "showRAMIndicator": true
        ])
        
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        setupStatusItems()
        startTimers()
        
        // Initial checks
        checkDiskSpace()
        checkMemory()
        
        // Observer for settings change
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: UserDefaults.didChangeNotification, object: nil)
    }
    
    @objc func settingsChanged() {
        setupStatusItems()
        checkDiskSpace()
        checkMemory()
    }

    func setupStatusItems() {
        let showHDD = UserDefaults.standard.bool(forKey: "showHDDIndicator")
        let showRAM = UserDefaults.standard.bool(forKey: "showRAMIndicator")
        
        if showHDD {
            if hddStatusItem == nil {
                hddStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                hddStatusItem?.menu = createMenu(for: "HDD")
                hddStatusItem?.button?.title = "HDD: -- GB"
            }
        } else {
            if let item = hddStatusItem {
                NSStatusBar.system.removeStatusItem(item)
                hddStatusItem = nil
            }
        }
        
        if showRAM {
            if ramStatusItem == nil {
                ramStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                ramStatusItem?.menu = createMenu(for: "RAM")
                ramStatusItem?.button?.title = "RAM: -- GB"
            }
        } else {
            if let item = ramStatusItem {
                NSStatusBar.system.removeStatusItem(item)
                ramStatusItem = nil
            }
        }
        
        // Quit the app if both are hidden
        if !showHDD && !showRAM {
            quitApp()
        }
    }

    func createMenu(for type: String) -> NSMenu {
        let menu = NSMenu()
        
        let prefsItem = NSMenuItem(title: "Preferences", action: #selector(openSettings), keyEquivalent: "")
        prefsItem.image = nil // Explicitly ensure no automatic system icon is added
        menu.addItem(prefsItem)
        
        menu.addItem(NSMenuItem(title: "Check Now", action: #selector(manualCheck), keyEquivalent: ""))
        
        if type == "HDD" {
            menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitHDD), keyEquivalent: ""))
        } else {
            menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitRAM), keyEquivalent: ""))
        }
        return menu
    }
    
    @objc func quitHDD() {
        UserDefaults.standard.set(false, forKey: "showHDDIndicator")
        setupStatusItems()
    }
    
    @objc func quitRAM() {
        UserDefaults.standard.set(false, forKey: "showRAMIndicator")
        setupStatusItems()
    }
    
    @objc func manualCheck() {
        checkDiskSpace()
        checkMemory()
    }

    func startTimers() {
        hddTimer?.invalidate()
        ramTimer?.invalidate()
        
        // HDD: 5 minutes
        hddTimer = Timer.scheduledTimer(timeInterval: 300.0, target: self, selector: #selector(checkDiskSpace), userInfo: nil, repeats: true)
        
        // RAM: 5 seconds
        ramTimer = Timer.scheduledTimer(timeInterval: 5.0, target: self, selector: #selector(checkMemory), userInfo: nil, repeats: true)
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView()
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 420),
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
            let values = try fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            let rawCapacity = values.volumeAvailableCapacityForImportantUsage ?? 0
            let gbAvailable = Double(rawCapacity) / 1_000_000_000.0 // Base-10 GB
            
            DispatchQueue.main.async {
                self.updateUI(for: self.hddStatusItem, type: "HDD", gbAvailable: gbAvailable, warningKey: "thresholdWarning", criticalKey: "thresholdCritical")
            }
        } catch {
            print("Disk read error: \(error)")
        }
    }
    
    @objc func checkMemory() {
        guard UserDefaults.standard.bool(forKey: "showRAMIndicator") else { return }
        
        let gbAvailable = getAvailableMemoryInGB()
        DispatchQueue.main.async {
            self.updateUI(for: self.ramStatusItem, type: "RAM", gbAvailable: gbAvailable, warningKey: "ramThresholdWarning", criticalKey: "ramThresholdCritical")
        }
    }
    
    func getAvailableMemoryInGB() -> Double {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        
        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        
        if result == KERN_SUCCESS {
            let pageSize = Double(vm_kernel_page_size)
            // Available memory = free + inactive
            let free = Double(vmStats.free_count) * pageSize
            let inactive = Double(vmStats.inactive_count) * pageSize
            let available = free + inactive
            return available / 1_000_000_000.0 // Base-10 GB
        }
        return 0
    }

    func updateUI(for statusItem: NSStatusItem?, type: String, gbAvailable: Double, warningKey: String, criticalKey: String) {
        guard let button = statusItem?.button else { return }
        
        let warning = UserDefaults.standard.double(forKey: warningKey)
        let critical = UserDefaults.standard.double(forKey: criticalKey)
        
        // Muted Dark Green (+20% brighter)
        var textColor = NSColor(srgbRed: 0.20, green: 0.65, blue: 0.20, alpha: 1.0)
        
        if gbAvailable <= critical {
            // Muted Dark Red (+20% brighter)
            textColor = NSColor(srgbRed: 0.85, green: 0.25, blue: 0.25, alpha: 1.0)
            sendNotification(type: type, gbAvailable: gbAvailable)
        } else if gbAvailable <= warning {
            // Muted Dark Yellow/Orange (+20% brighter)
            textColor = NSColor(srgbRed: 0.90, green: 0.65, blue: 0.0, alpha: 1.0)
        }
        
        let text = String(format: "\(type): %.1f GB", gbAvailable)
        
        // Create attributed string to color the text
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: textColor,
            .font: NSFont.menuBarFont(ofSize: 0)
        ]
        
        button.attributedTitle = NSAttributedString(string: text, attributes: attributes)
        button.image = nil // Ensure no icons are shown
    }
    
    func sendNotification(type: String, gbAvailable: Double) {
        let now = Date()
        
        if type == "HDD" {
            if let last = lastAlertTimeHDD, now.timeIntervalSince(last) < 3600 { return }
            lastAlertTimeHDD = now
        } else if type == "RAM" {
            if let last = lastAlertTimeRAM, now.timeIntervalSince(last) < 3600 { return }
            lastAlertTimeRAM = now
        }
        
        let content = UNMutableNotificationContent()
        content.title = "Critical \(type) Warning"
        content.body = String(format: "Your available \(type) has dropped to %.1f GB remaining.", gbAvailable)
        content.sound = .defaultCritical
        
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
