# System Volume Monitor: macOS Implementation Specs

## Overview
A lightweight, high-performance macOS utility designed for real-time storage monitoring directly from the Menu Bar. The application provides instant visual feedback on disk capacity and proactive alerting to prevent system slowdowns or data loss.

## Technology Stack Justification
**Language: Swift (with AppKit / SwiftUI)**
Swift is unquestionably the optimal choice for this application.
- **Resource Efficiency**: Native Swift apps consume negligible CPU/RAM, critical for a tool running 24/7 in the background. Electron or Python wrappers would be unnecessarily bloated.
- **Native APIs**: Direct integration with Apple's `Foundation` (FileManager) for accurate, low-level disk readings, and `NSStatusBar` for perfect Menu Bar integration.
- **Aesthetics**: Immediate access to `SF Symbols` which natively support Apple's hierarchical coloring and adapt perfectly to macOS Light/Dark modes. 

## Core Requirements & Features

### 1. Persistent Menu Bar Interface
- **Visual Indicator**: An SF Symbol (e.g., `internaldrive`) residing in the macOS Menu Bar.
- **Real-time Metrics**: Digital readout of available storage in GB displayed adjacent to the icon (inspired by the macOS battery percentage indicator).
- **Dynamic Status Coloring**: The HDD icon dynamically shifts color based on capacity thresholds:
    - 🟢 **Optimal (Green)**: Space > 50 GB.
    - 🟡 **Warning (Yellow)**: Space between 50 GB and 10 GB.
    - 🔴 **Critical (Red)**: Space between 10 GB and 0 GB.

### 2. Interactive Menu Popover (Feature Expansion)
Clicking the Menu Bar item will reveal a sleek, native drop-down popover (`NSPopover`) containing:
- **Detailed Storage Breakdown**: A visual progress bar detailing Total vs. Used capacity.
- **Multi-Volume Support (Optional)**: A drop-down list or separate rows for monitoring attached external drives or Time Machine volumes.
- **Trend Sparkline**: A tiny, elegant line chart showing space consumption over the last 30 days.
- **Quick Actions**: 
  - *Manage Storage*: One-click to open native macOS Storage Management settings.
  - *Empty Trash*: Quick action to immediately free up space.

### 3. Monitoring & Background Execution
- **Architecture**: Swift-based background process ensuring minimal footprint.
- **Polling Logic**: Intelligent refresh intervals (e.g., using `NSWorkspace` notifications) to minimize disk wake-ups.
- **Alerting System**: Automated macOS native notifications (pop-ups) triggered. A default warning is triggered when space is 5 GB or less.

### 4. User Configuration (Settings Menu)
Accessible via a gear icon in the popover, allowing for:
- **Threshold Calibration**: Custom numeric input for Green, Yellow, and Red status levels.
- **Alarm Management**: Toggleable notification settings.
- **Launch Settings**: Option to start the utility automatically at system login (`SMAppService`).

## Design Philosophy & Recommendations
- **Native Experience**: Adherence to Apple Human Interface Guidelines (HIG). Use standard macOS blur and vibrancy effects (`NSVisualEffectView`).
- **Zero Distraction**: The app should be completely silent until a threshold is crossed or the user interacts with it.
- **App Store Readiness**: Ensure the tool is fully sandboxed so it can be easily distributed via the Mac App Store or as a notarized DMG.