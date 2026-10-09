# TO_DO — Audit Results and Fix Status

Audit: 2026-09-28. Fixes: 2026-09-28.
Test machine: Mac16,7, Apple M4 Pro, 14 cores, 24 GB RAM, macOS 26.6.2.
Only this machine was tested. Results for M1/M2/M3/Intel are not verified.

## Summary

| Area | Before | After |
|------|--------|-------|
| HDD  | Correct | Correct. Tooltip shows total and used %. |
| CPU  | Correct. Wrong values after ~248 days uptime. Out-of-schedule reads could spike. | Correct. Wrap-safe. Samples under 0.5 s are skipped. |
| RAM  | Too high (9.6 GB vs ~6.8 GB) | Activity Monitor method. Tooltip shows memory pressure. |
| TEMP | One slow E-core sensor (`Te0T`). +4 °C in 25 s under full load. | Hottest CPU cluster sensor. 50.7 °C idle, 72.5 °C under load (`Tpx1`). |
| Memory | 16 MB at start, 45 MB after 28 days | 17 MB at start. No leak found in the app code. See item 1. |

Legend: ✅ fixed · ⚠️ partly fixed · ⏭️ not done (by request)

---

## P1 — Bugs

### 1. ⚠️ Memory grows over time (16 MB → 45 MB)
Stress tests (old code → new code):

| Action | Old | New |
|--------|-----|-----|
| Open Preferences once | +12 MB | +12 MB |
| Open/close Preferences 40× more | (included above) | +2.6 MB |
| Open a menu once | +5.5 MB | +2.7 to +5.5 MB |
| Open a menu 40× more | — | +1 MB |
| 200 settings writes | +0.6 MB | +0.6 MB |
| Hide/show an indicator 20× | **crash** | +1.7 MB |
| 1 s polling for 3 min | flat | flat |

- Result: the growth is mostly a one-time cost the first time you open Preferences (SwiftUI) or a menu (AppKit). It is live framework data. `malloc_zone_pressure_relief` returns nothing.
- Fixed: the Preferences window and its SwiftUI view are now freed on close.
- Not fixable in app code: AppKit keeps one `CAContext` for each status item it ever made. This is the most likely source of the 578 contexts after 28 days (sleep/wake and display changes can make status items again).
- To remove the 12 MB Preferences cost: build Preferences with AppKit (item 15).

### 1a. ✅ NEW: "Hide … Indicator" crashed the app
- `NSStatusBar.removeStatusItem` writes to UserDefaults. That posted `didChangeNotification` again while `setupStatusItems` still held an `inout` access. Swift stopped the app ("Fatal access conflict").
- Fix: status items are in a dictionary (no `inout`), and a settings change that arrives during an update runs after it, not inside it.

### 1b. ✅ NEW: "Hide TEMP Indicator" did nothing
- The menu wrote `showTEMPIndicator`. The app reads `showTempIndicator`.
- Fix: each metric has one `showKey` (`Metric` enum).

### 2. ✅ App could never start again after hiding all indicators
- Hiding the last indicator from its menu now quits without saving it as hidden.
- In Preferences, the last visible indicator's toggle is disabled.
- At launch, if all four are hidden (from an old version), all four are shown again.

### 3. ✅ White text was not readable on a light menu bar
- Normal state now uses a plain title. AppKit then uses the menu bar's own text color.
- Warning/critical colors are unchanged.
- **Not visually verified** (no screen capture permission during the fix). Check in light mode.

### 4. ✅ TEMP read the wrong kind of sensor
- At first read, the app lists all SMC keys (about 0.6 s, on a background queue) and keeps the CPU sensors of this Mac.
- Apple Silicon: it reads the per-cluster maximum keys `Tpx*` (P-cores) and `Tex*` (E-cores) when they exist. Checked on M4 Pro: they equal the max of all 117 `Tp*`/`Te*` keys, idle and under load. Otherwise it reads all `Tp*`/`Te*`/`Tf*` keys.
- Intel: `TC0P`/`TC0D`/`TC0E`/`TC0F`, `TC1C`…, `TCXC`. Not tested.
- Shows the hottest valid value (10–120 °C). Tooltip names the sensor.
- Read cost: about 3 ms every 5 s (was 2 SMC calls per key plus `Mirror` allocations).
- If no sensor gives a value, it lists the keys again after 5 min.
- Note: `Tp*` keys read a fixed 40.0 °C when P-cores are idle. The idle value is therefore at least 40 °C on M4 Pro.

### 5. ✅ RAM "available" was too high (verified)
- Verified with `vm_stat`: anonymous + file-backed pages = active + inactive + speculative, exactly. So purgeable pages (part of anonymous) were counted twice, and at least 3.3 GiB of "inactive" was app memory.
- New formula: `available = total − (internal − purgeable + wired + compressor) × page size`. Same as Activity Monitor.
- Tooltip shows memory pressure (`kern.memorystatus_vm_pressure_level`).

---

## P2 — Correctness and behavior

6. ✅ Settings changes now compare a snapshot of the used keys. Window-frame and status-item-position writes do nothing. Only changed visibility or intervals restart timers. Thresholds/display changes redraw from the last readings (no new CPU sample).
7. ✅ Launch at Login state is read from `SMAppService.mainApp.status`, not stored. "Requires approval" shows a hint and an "Open Login Items" button.
8. ✅ "Show used %" mode has its own thresholds: HDD 90 %/97 %, RAM 85 %/95 % (warning/critical). Preferences shows the thresholds of the active mode.
9. ✅ Preferences shows a note and an "Open Notifications" button when notifications are denied.
10. ✅ CPU ticks are read as `UInt32` with wrapping per-core deltas.
11. ✅ SMC: only `flt` (4 bytes) and `sp78` (2 bytes) keys are used. No blind fallback.
12. ✅ SMC: every call checks the SMC result code.
13. ✅ Units are documented in the README and in code comments (HDD: 10⁹ bytes like Finder; RAM: 2³⁰ bytes like Activity Monitor).

### 13a. ✅ NEW: `mach_host_self()` was called on every poll
- Each call adds a reference to the host port that is never released.
- Fix: the host port is read once and kept.

---

## P3 — Memory footprint and CPU cost

14. ⚠️ See item 1.
15. ⏭️ Remove the SwiftUI `App` lifecycle / build Preferences with AppKit. Not done (by request). Expected gain: about 4 MB at start, about 12 MB after Preferences was opened.
16. ✅ The menu bar is redrawn only when the text or level changes. The font is created once.
17. ✅ Timers have 10 % tolerance and run in common run-loop modes (values also update while a menu is open).
18. ✅ `DispatchQueue.main.async` removed from the checks. Only the SMC read goes to a background queue and back.
19. ✅ SMC key type and size are cached. Bytes are read from the tuple directly (no `Mirror`, no arrays).
20. ✅ `build.sh` compiles with `-O`.

---

## P4 — Cleanup and polish

21. ✅ Window title "System Monitor Settings", autosave name `SystemMonitorSettingsWindow`.
22. ✅ Settings window is 600 pt tall (scrolls) and uses the normal window level.
23. ✅ `build.sh`: `set -euo pipefail`, `CFBundleVersion`, `LSMinimumSystemVersion` 13.0, `-target <arch>-apple-macos13.0`, explicit `codesign --sign -`.
24. ✅ Unused SMC code removed (write selector, unused decoders, `isConnected`, string-based key API).
25. ✅ Tooltips: HDD/RAM (available, total, used %, memory pressure), CPU, TEMP (sensor key and count).
26. ✅ README and specs updated.

---

## Still open

- ⏭️ Item 15 (SwiftUI removal), by request.
- Check the normal text color on a light menu bar (item 3).
- Test TEMP on M1/M2/M3 and Intel Macs.
- Leave the app running for some days and compare with the old 45 MB. Command: `footprint $(pgrep -f System_Monitor.app)`.
