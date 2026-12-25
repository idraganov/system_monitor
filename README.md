# System Monitor

A lightweight, high-performance macOS utility designed for real-time storage, memory, CPU, and temperature monitoring directly from the Menu Bar. The application provides instant visual feedback on system capacities and proactive alerting to prevent system slowdowns or data loss.

## Features

- **Persistent Menu Bar Interfaces**: Separate indicators (an icon and a value) in the macOS Menu Bar, displaying real-time available storage, memory (in GB), CPU usage (in %), and CPU temperature (in °C).
- **Dynamic Text Coloring & Native Typography**: Indicator text uses a 12pt system font (optimized midway for readability and compact menu bar spacing) and dynamically shifts colors based on capacity/usage thresholds:
  - ⚪ **Optimal**: The standard menu bar text color (adapts to light and dark menu bars) within safe limits.
  - 🟡 **Warning (Yellow, with a triangle)**: Past the Warning threshold.
  - 🔴 **Critical (Red, with a filled triangle)**: Past the Critical threshold.
- **Customizable Settings**: A user interface (accessible via preferences) to adjust the Warning and Critical thresholds for HDD, RAM, CPU, and TEMP.
- **Display Modes**: Toggle between showing available GB or used percentage for HDD and RAM. Each mode has its own thresholds (available GB, or used %).
- **Menu Details**: Each menu shows the current values, a graph of the last hour (not for storage, which changes slowly), memory pressure, swap, load and thermal state.
- **Top Processes**: The CPU, TEMP and RAM menus list the five processes that use the most CPU or memory, with a link to Activity Monitor. `/usr/bin/top` supplies the list and runs only while a menu is open.
- **Disk Trend**: The HDD menu compares the available space with yesterday and last week, as soon as there is enough data.
- **Menu Bar Modes**: Separate items, one combined item, or only problems (one small icon until a value passes its Warning limit).
- **°C or °F**, and a button that resets all settings.
- **Tooltips**: Hover an indicator for details (total capacity, memory pressure, the hottest CPU sensor).
- **Configurable Polling**: Adjustable refresh intervals for each metric (HDD, RAM, CPU, TEMP).
- **Launch at Login**: Optional automatic startup on boot via macOS Login Items.
- **Visibility Toggles**: Independently show or hide indicators. Hiding an indicator from its menu removes it; hiding the last indicator exits the app (it is visible again on the next launch).
- **Automated Alerts**: Uses macOS native notifications when a metric stays in the Critical range: storage at once, memory after 10 seconds, CPU and temperature after 30 seconds. You can change the time or turn alerts off for each metric, and snooze all alerts from the menu. One problem sends one alert. The next alert for the same metric is possible after it has been out of the Critical range for 5 minutes.
- **Safe Settings**: Numbers are saved when you finish editing. Preferences tells you when the Critical and Warning limits are the wrong way around.
- **Low Resource Usage**: Built natively in Swift. About 17 MB after launch; opening Preferences the first time adds about 12 MB (SwiftUI), and the menu about 3–5 MB. The menu bar is redrawn only when a value changes, and timers allow macOS to group wake-ups. Default polling: storage every 5 minutes, memory every 5 seconds, CPU every 2 seconds, temperature every 5 seconds.

## Technology Stack

- **Language**: Swift
- **Frameworks**: SwiftUI, AppKit, UserNotifications, IOKit
- **System APIs**: Uses `URL.resourceValues` for disk capacity, low-level `mach` kernel bridges (`host_statistics64`, `host_processor_info`) for memory and CPU, and `IOKit` SMC (System Management Controller) for CPU die temperature.
- **Minimum macOS**: 13 (Ventura), needed for Launch at Login (`SMAppService`).
- **Architecture**: Runs purely as a background Menu Bar agent (`LSUIElement`) without a prominent dock icon.

> **Note**: The temperature feature reads from the Apple SMC via `IOKit`, which is an undocumented/private API. This means the app **cannot** be distributed on the Mac App Store, but works perfectly as a standalone `.app` bundle. No root/sudo privileges are required.

## How the Values Are Measured

- **HDD**: "Available for important usage" on the startup volume, the same value Finder shows. Unit: GB = 10⁹ bytes (like Finder).
- **RAM**: Available = total − (app memory + wired + compressed), the same split as Activity Monitor. App memory is anonymous memory minus purgeable memory. Unit: GB = 2³⁰ bytes (like Activity Monitor). Little available memory is normal on macOS, so it gives a warning at most. RAM is critical when macOS also reports memory pressure. The default GB limits scale with the installed memory.
- **CPU**: Busy share of all cores from the per-core tick counters between two polls.
- **TEMP**: The average of the active CPU core sensors, smoothed over the last 3 readings. Sleeping cores read 0-5 °C and are skipped. The hottest single sensor is in the tooltip: it can jump 20-30 °C when one core wakes for a short task, so the app does not use it for the color or the alert. The default critical limit is 90 °C: on an M4 Pro the average stays at 80-86 °C under full load while single sensors pass 100 °C. TEMP is also critical when macOS reports a serious thermal state. At first launch the app lists all SMC keys once (about 0.6 s, off the main thread) and keeps the CPU sensors this Mac has. On Apple Silicon it reads the per-core `Tp*`/`Te*`/`Tf*` keys and skips the per-cluster maximum keys (`Tpx*`/`Tex*`). On Intel it reads the `TC*` keys. Only tested on an M4 Pro. Different tools can show different CPU temperatures: Apple does not publish one official value.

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
4. If successful, the script will compile the Swift code, generate the necessary `Info.plist`, and output a `System_Monitor.app` bundle in the same directory.
5. Double-click `System_Monitor.app` to run it! You can also drag it into your `Applications` folder and add it to your macOS Login Items to start automatically on boot.

To keep a launcher in the Dock, drag `System_Monitor.app` from Finder to the app section of the Dock. The build packages the Pulse icon from `assets/AppIcon.png` at all standard macOS icon sizes. The app still runs as a menu bar utility.

## Project Structure

- `main.swift`: Contains the core application delegate, the `SettingsView` built in SwiftUI, Mach kernel memory polling, CPU usage tracking, and notification logic.
- `smc_reader.swift`: Self-contained SMC (System Management Controller) reader that communicates with the `AppleSMC` kernel extension via IOKit. Discovers the CPU temperature sensors of the Mac it runs on and returns their average and the hottest one. Decodes the `flt` (Apple Silicon) and `sp78` (Intel) data types.
- `build.sh`: A shell script that acts as the compilation pipeline to package the Swift files into a proper macOS `.app` bundle.
- `alerts.swift`: Decides when a critical value sends a notification.
- `history.swift`: The one-hour history and the hourly disk log (`~/Library/Application Support/com.draganov.systemmonitor/disk-history.json`, 8 days, about 10 KB).
- `processes.swift`: Reads the top processes.
- `menu_panel.swift`: The details and graph at the top of each menu.
- `number_field.swift`: The number field used in Preferences.
