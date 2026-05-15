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

// Formatter to handle the numeric inputs gracefully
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
    
    private let formatter = GBFormatter()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Storage Thresholds (GB)")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Image(systemName: "circle.fill").foregroundColor(.yellow)
                    Text("Warning (Yellow Limit):")
                    Spacer()
                    TextField("GB", value: $thresholdWarning, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                    Text("GB")
                }
                
                HStack {
                    Image(systemName: "circle.fill").foregroundColor(.red)
                    Text("Critical (Red Alarm Limit):")
                    Spacer()
                    TextField("GB", value: $thresholdCritical, formatter: formatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .multilineTextAlignment(.trailing)
                    Text("GB")
                }
            }
            .padding(.horizontal, 5)
            
            Divider()
            
            VStack(alignment: .leading, spacing: 8) {
                Text("• Icon stays Green when space is above the Warning threshold.")
                Text("• OS Notification automatically triggers when it hits Critical.")
            }
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(25)
        .frame(width: 420, height: 240)
    }
}

// MARK: - Main Application Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?
    var lastAlertTime: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register default UserDefaults in case they are not set yet
        UserDefaults.standard.register(defaults: [
            "thresholdWarning": 20.0,
            "thresholdCritical": 5.0
        ])
        
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error = error {
                print("Notification authorization error: \(error)")
            }
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: "HDD")
            button.title = " -- GB"
            
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Check Now", action: #selector(checkDiskSpace), keyEquivalent: "r"))
            menu.addItem(NSMenuItem(title: "Preferences...", action: #selector(openSettings), keyEquivalent: ","))
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: "Quit HDD Tracker", action: #selector(quitApp), keyEquivalent: "q"))
            
            statusItem.menu = menu
        }
        
        // 5 minute polling
        Timer.scheduledTimer(timeInterval: 300.0, target: self, selector: #selector(checkDiskSpaceTimer), userInfo: nil, repeats: true)
        
        checkDiskSpace()
        
        // Observers so if user changes settings, it live updates the icon
        NotificationCenter.default.addObserver(self, selector: #selector(checkDiskSpace), name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView()
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 240),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false)
            window.center()
            window.setFrameAutosaveName("HDDSettingsWindow")
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.title = "HDD Tracker Settings"
            window.level = .floating
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func checkDiskSpaceTimer() {
        checkDiskSpace()
    }

    @objc func checkDiskSpace() {
        let fileURL = URL(fileURLWithPath: "/")
        do {
            let values = try fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            let rawCapacity = values.volumeAvailableCapacityForImportantUsage ?? 0
            let gbAvailable = Double(rawCapacity) / 1_000_000_000.0 // Apple uses base-10 GB
            
            DispatchQueue.main.async {
                self.updateUI(gbAvailable: gbAvailable)
            }
        } catch {
            print("Disk read error: \(error)")
        }
    }

    func updateUI(gbAvailable: Double) {
        guard let button = statusItem.button else { return }
        
        button.title = String(format: " %.1f GB", gbAvailable)
        
        // Pull thresholds from User Defaults
        let thresholdWarning = UserDefaults.standard.double(forKey: "thresholdWarning")
        let thresholdCritical = UserDefaults.standard.double(forKey: "thresholdCritical")
        
        var iconColor: NSColor = .systemGreen
        
        if gbAvailable <= thresholdCritical {
            iconColor = .systemRed
            sendNotification(gbAvailable: gbAvailable)
        } else if gbAvailable <= thresholdWarning {
            iconColor = .systemYellow
        }
        
        let config = NSImage.SymbolConfiguration(hierarchicalColor: iconColor)
        let icon = NSImage(systemSymbolName: "internaldrive.fill", accessibilityDescription: "HDD")?.withSymbolConfiguration(config)
        button.image = icon
    }
    
    func sendNotification(gbAvailable: Double) {
        if let last = lastAlertTime, Date().timeIntervalSince(last) < 3600 { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Critical Storage Warning"
        content.body = String(format: "Your primary volume has dropped to %.1f GB remaining.", gbAvailable)
        content.sound = .defaultCritical
        
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if error == nil {
                self.lastAlertTime = Date()
            }
        }
    }
}
