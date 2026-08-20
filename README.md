# System Tracker (formerly HDD Tracker)

A lightweight, high-performance macOS utility designed for real-time storage, memory, CPU, and temperature monitoring directly from the Menu Bar. The application provides instant visual feedback on system capacities and proactive alerting to prevent system slowdowns or data loss.

## Features

- **Persistent Menu Bar Interfaces**: Separate text-based indicators residing in the macOS Menu Bar displaying real-time available storage, memory (in GB), CPU usage (in %), and CPU temperature (in °C).
- **Dynamic Text Coloring & Native Typography**: Indicator text uses an 11pt system font (one step down for a clean, compact appearance) and dynamically shifts colors based on capacity/usage thresholds:
  - ⚪ **Optimal (White)**: Standard Apple UI-consistent white text within safe limits.
  - 🟡 **Warning (Muted Yellow - 30% Transparency)**: Past the Warning threshold.
  - 🔴 **Critical (Muted Red - 30% Transparency)**: Past the Critical threshold.
- **Customizable Settings**: A user interface (accessible via preferences) to adjust the Warning and Critical thresholds for HDD, RAM, CPU, and TEMP.
- **Display Modes**: Toggle between showing available GB or used percentage for HDD and RAM.
- **Configurable Polling**: Adjustable refresh intervals for each metric (HDD, RAM, CPU, TEMP).
- **Launch at Login**: Optional automatic startup on boot via macOS Login Items.
- **Visibility Toggles**: Independently show or hide indicators. Hiding an indicator from its menu removes it; hiding the last indicator exits the app.
- **Automated Alerts**: Uses macOS native push notifications to warn you when storage, memory, CPU, or temperature crosses the Critical limit.
- **Low Resource Usage**: Built natively in Swift ensuring minimal background CPU and RAM consumption. Default polling: storage every 5 minutes, memory every 5 seconds, CPU every 2 seconds, temperature every 5 seconds.

## Technology Stack

- **Language**: Swift
- **Frameworks**: SwiftUI, AppKit, UserNotifications, IOKit
- **System APIs**: Uses `FileManager` for disk capacity, low-level `mach` kernel bridges (`host_statistics64`) for accurate memory tracking, and `IOKit` SMC (System Management Controller) for CPU die temperature.
- **Architecture**: Runs purely as a background Menu Bar agent (`LSUIElement`) without a prominent dock icon.

> **Note**: The temperature feature reads from the Apple SMC via `IOKit`, which is an undocumented/private API. This means the app **cannot** be distributed on the Mac App Store, but works perfectly as a standalone `.app` bundle. No root/sudo privileges are required.

## How to Build and Run

1. Open your terminal and navigate to the project directory.
2. Make the build script executable (if it isn't already):
   ```bash
   chmod +x build.sh
   ```
3. Run the build script:
   ```bash
   ./build.sh
   ```
4. If successful, the script will compile the Swift code, generate the necessary `Info.plist`, and output an `HDD_Tracker.app` bundle in the same directory.
5. Double-click `HDD_Tracker.app` to run it! You can also drag it into your `Applications` folder and add it to your macOS Login Items to start automatically on boot.

## Project Structure

- `main.swift`: Contains the core application delegate, the `SettingsView` built in SwiftUI, Mach kernel memory polling, CPU usage tracking, and notification logic.
- `smc_reader.swift`: Self-contained SMC (System Management Controller) reader that communicates with the `AppleSMC` kernel extension via IOKit to read CPU die temperature. Handles multiple data types (`sp78`, `flt`, etc.) and auto-discovers the correct SMC key for both Intel and Apple Silicon Macs.
- `build.sh`: A shell script that acts as the compilation pipeline to package the Swift files into a proper macOS `.app` bundle.
- `hdd_volume_tracker_specs.md`: The project specifications and feature roadmap for the application.