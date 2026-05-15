# System Monitor (HDD & RAM): macOS Implementation Specs

## Overview
A lightweight, high-performance macOS utility designed for real-time storage and memory monitoring directly from the Menu Bar. The application provides instant visual feedback on capacity and proactive alerting to prevent system slowdowns or data loss.

## Technology Stack Justification
**Language: Swift (with AppKit / SwiftUI)**
Swift is unquestionably the optimal choice for this application.
- **Resource Efficiency**: Native Swift apps consume negligible CPU/RAM, critical for a tool running 24/7 in the background.
- **Native APIs**: Direct integration with Apple's `Foundation` (FileManager) for accurate, low-level disk readings, `mach` kernel APIs (`host_statistics64`) for precise memory metrics, and `NSStatusBar` for Menu Bar integration.

## Core Requirements & Features

### 1. Persistent Menu Bar Interface
- **Visual Indicators**: Separate text-based indicators in the menu bar for HDD and RAM (e.g., `HDD: 50.0 GB` and `RAM: 4.0 GB`). No icons are used.
- **Dynamic Text Coloring**: The text dynamically shifts color based on custom thresholds using custom, muted RGB values:
    - 🟢 **Optimal (Muted Green)**: Capacity is above warning limits.
    - 🟡 **Warning (Muted Yellow)**: Capacity is below warning limits.
    - 🔴 **Critical (Muted Red)**: Capacity is below critical limits.

### 2. Monitoring & Background Execution
- **Architecture**: Swift-based background process ensuring minimal footprint.
- **Polling Logic**: 
  - HDD: 5-minute intervals.
  - RAM: 5-second intervals via `host_statistics64` Mach kernel bridge.
- **Alerting System**: Automated macOS native notifications (pop-ups) triggered when metrics cross the critical threshold.

### 3. User Configuration (Settings Menu)
Accessible via the 'Preferences...' menu item under either indicator, allowing for:
- **Threshold Calibration**: Custom numeric input for HDD and RAM limits.
    - HDD Defaults: Warning at 20 GB, Critical at 5 GB.
    - RAM Defaults (optimized for 24 GB systems): Warning at 4.0 GB, Critical at 1.5 GB.
- **Visibility Toggles**: Toggle either the HDD or RAM indicators on or off. Quitting the last visible indicator cleanly exits the application.

## Design Philosophy & Recommendations
- **Native Experience**: Adherence to Apple Human Interface Guidelines (HIG).
- **Zero Distraction**: The app uses muted colors to remain unobtrusive until limits are reached, providing completely silent monitoring unless thresholds are crossed.
- **App Store Readiness**: Ensure the tool is fully sandboxed so it can be easily distributed via the Mac App Store or as a notarized DMG.