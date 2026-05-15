# HDD Tracker

A lightweight, high-performance macOS utility designed for real-time storage monitoring directly from the Menu Bar. The application provides instant visual feedback on disk capacity and proactive alerting to prevent system slowdowns or data loss.

## Features

- **Persistent Menu Bar Interface**: An icon residing in the macOS Menu Bar displaying real-time available storage (in GB).
- **Dynamic Status Coloring**: The HDD icon dynamically shifts color based on capacity thresholds:
  - 🟢 **Optimal (Green)**: Space above the Warning threshold.
  - 🟡 **Warning (Yellow)**: Space below the Warning threshold (default: 20 GB).
  - 🔴 **Critical (Red)**: Space below the Critical threshold (default: 5 GB).
- **Customizable Settings**: A user interface (accessible via preferences) to adjust the Warning and Critical storage thresholds.
- **Automated Alerts**: Uses macOS native push notifications to warn you when your storage drops to the Critical limit.
- **Low Resource Usage**: Built natively in Swift ensuring minimal background CPU and RAM consumption. Automatically polls storage every 5 minutes.

## Technology Stack

- **Language**: Swift
- **Frameworks**: SwiftUI, AppKit, UserNotifications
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

- `main.swift`: Contains the core application delegate, the `SettingsView` built in SwiftUI, and the polling/notification logic.
- `build.sh`: A shell script that acts as the compilation pipeline to package the loose Swift file into a proper macOS `.app` bundle.
- `hdd_volume_tracker_specs.md`: The initial project specifications and feature roadmap for the application.
