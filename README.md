# System Tracker (formerly HDD Tracker)

A lightweight, high-performance macOS utility designed for real-time storage and memory monitoring directly from the Menu Bar. The application provides instant visual feedback on system capacities and proactive alerting to prevent system slowdowns or data loss.

## Features

- **Persistent Menu Bar Interfaces**: Separate text-based indicators residing in the macOS Menu Bar displaying real-time available storage, memory (in GB), and CPU usage (in %).
- **Dynamic Text Coloring**: The indicator text dynamically shifts color based on capacity/usage thresholds (using custom muted colors for aesthetics):
  - 🟢 **Optimal (Muted Green)**: Within safe limits.
  - 🟡 **Warning (Muted Yellow)**: Past the Warning threshold.
  - 🔴 **Critical (Muted Red)**: Past the Critical threshold.
- **Customizable Settings**: A user interface (accessible via preferences) to adjust the Warning and Critical thresholds for HDD, RAM, and CPU.
- **Display Modes**: Toggle between showing available GB or used percentage for HDD and RAM.
- **Configurable Polling**: Adjustable refresh intervals for each metric (HDD, RAM, CPU).
- **Launch at Login**: Optional automatic startup on boot via macOS Login Items.
- **Visibility Toggles**: Independently show or hide indicators. Hiding an indicator from its menu removes it; hiding the last indicator exits the app.
- **Automated Alerts**: Uses macOS native push notifications to warn you when storage, memory, or CPU crosses the Critical limit.
- **Low Resource Usage**: Built natively in Swift ensuring minimal background CPU and RAM consumption. Default polling: storage every 5 minutes, memory every 5 seconds, CPU every 2 seconds.

## Technology Stack

- **Language**: Swift
- **Frameworks**: SwiftUI, AppKit, UserNotifications
- **System APIs**: Uses `FileManager` for disk capacity and low-level `mach` kernel bridges (`host_statistics64`) for accurate memory tracking.
- **Architecture**: Runs purely as a background Menu Bar agent (`LSUIElement`) without a prominent dock icon.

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

- `main.swift`: Contains the core application delegate, the `SettingsView` built in SwiftUI, Mach kernel memory polling, and notification logic.
- `build.sh`: A shell script that acts as the compilation pipeline to package the loose Swift file into a proper macOS `.app` bundle.
- `hdd_volume_tracker_specs.md`: The project specifications and feature roadmap for the application.