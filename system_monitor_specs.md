# System Monitor (HDD, RAM, CPU & TEMP): macOS Implementation Specs

## Overview
A lightweight, high-performance macOS utility designed for real-time storage, memory, CPU, and temperature monitoring directly from the Menu Bar. The application provides instant visual feedback on system capacities and proactive alerting to prevent system slowdowns or data loss.

## Technology Stack Justification
**Language: Swift (with AppKit / SwiftUI)**
Swift is unquestionably the optimal choice for this application.
- **Resource Efficiency**: Native Swift apps consume negligible CPU/RAM, critical for a tool running 24/7 in the background.
- **Native APIs**: Direct integration with Apple's `Foundation` (FileManager) for accurate, low-level disk readings, `mach` kernel APIs (`host_statistics64`) for precise memory metrics, `IOKit` SMC (System Management Controller) for CPU die temperature, and `NSStatusBar` for Menu Bar integration.

## Core Requirements & Features

### 1. Persistent Menu Bar Interface
- **Visual Indicators**: Separate text-based indicators in the menu bar for HDD, RAM, CPU, and TEMP (e.g., `HDD: 50.0 GB`, `RAM: 4.0 GB`, `CPU: 12%`, `TEMP: 52°C`). No icons are used. Compact 12pt font (midway size) with monospaced digits for stability.
- **Dynamic Text Coloring**: The text dynamically shifts color based on custom thresholds:
    - ⚪ **Optimal**: Standard menu bar text color (adapts to light and dark menu bars) within safe limits.
    - 🟡 **Warning (Muted Yellow - 30% Transparency)**: Capacity/usage is past warning limits.
    - 🔴 **Critical (Muted Red - 30% Transparency)**: Capacity/usage is past critical limits.

### 2. Monitoring & Background Execution
- **Architecture**: Swift-based background process ensuring minimal footprint.
- **Polling Logic**: 
  - HDD: 5-minute intervals.
  - RAM: 5-second intervals via `host_statistics64` Mach kernel bridge. Available = total − (app memory + wired + compressed), as in Activity Monitor.
  - CPU: 2-second intervals via `host_processor_info` Mach kernel bridge.
  - TEMP: 5-second intervals via IOKit SMC (`AppleSMC` service). Shows the average of the active CPU core sensors (sleeping cores are skipped), smoothed over the last 3 readings. The critical alert fires only after 3 critical readings in a row.
- **Alerting System**: Automated macOS native notifications (pop-ups) triggered when metrics cross the critical threshold.

### 3. User Configuration (Settings Menu)
Accessible via the 'Preferences...' menu item under any indicator, allowing for:
- **Threshold Calibration**: Custom numeric input for HDD, RAM, CPU, and TEMP limits.
    - HDD Defaults: Warning at 20 GB, Critical at 5 GB available (or 90% / 97% used in percent mode).
    - RAM Defaults (optimized for 24 GB systems): Warning at 4.0 GB, Critical at 1.5 GB available (or 85% / 95% used in percent mode).
    - CPU Defaults: Warning at 80%, Critical at 95%.
    - TEMP Defaults: Warning at 80°C, Critical at 95°C.
- **Visibility Toggles**: Toggle HDD, RAM, CPU, or TEMP indicators on or off. Hiding the last visible indicator from its menu cleanly exits the application; it is visible again on the next launch. In Preferences, the last visible indicator cannot be turned off.

## Design Philosophy & Recommendations
- **Native Experience**: Adherence to Apple Human Interface Guidelines (HIG).
- **Zero Distraction**: The app uses muted colors to remain unobtrusive until limits are reached, providing completely silent monitoring unless thresholds are crossed.
- **Distribution**: The TEMP feature uses the undocumented `AppleSMC` IOKit service, which prevents Mac App Store distribution. The app is distributed as a standalone `.app` bundle or notarized DMG. No root/sudo privileges are required.