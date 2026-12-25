import Foundation

struct HistoryPoint: Codable, Equatable {
    let time: TimeInterval   // seconds since 1970
    var value: Double
}

/// The last hour of one metric, as 10-second averages. Kept in memory only.
struct MetricHistory {
    static let span: TimeInterval = 3600
    private static let bucket: TimeInterval = 10

    private(set) var points: [HistoryPoint] = []
    private var samplesInLast = 0

    mutating func add(_ value: Double, at time: TimeInterval) {
        let slot = (time / Self.bucket).rounded(.down) * Self.bucket
        if let last = points.last, last.time == slot {
            samplesInLast += 1
            points[points.count - 1].value += (value - last.value) / Double(samplesInLast)
        } else {
            points.append(HistoryPoint(time: slot, value: value))
            samplesInLast = 1
        }
        points.removeAll { $0.time < time - Self.span }
    }
}

/// Available disk space, one sample per hour for 30 days. Saved to disk, so trends survive a restart.
final class DiskLog {
    private static let interval: TimeInterval = 3600
    private static let maximumAge: TimeInterval = 30 * 86_400

    private let url: URL
    private(set) var points: [HistoryPoint] = []

    init(url: URL) {
        self.url = url
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([HistoryPoint].self, from: data) {
            points = saved
        }
    }

    static func defaultURL() -> URL {
        URL.applicationSupportDirectory
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "SystemMonitor", isDirectory: true)
            .appendingPathComponent("disk-history.json")
    }

    func record(_ availableGB: Double, at time: TimeInterval) {
        points.removeAll { $0.time > time || $0.time < time - Self.maximumAge }   // also drops samples from a wrong clock
        if let last = points.last, time - last.time < Self.interval { return }
        points.append(HistoryPoint(time: time, value: availableGB))
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(points).write(to: url, options: .atomic)
        } catch {
            print("Disk history error: \(error)")
        }
    }

    /// Change in available GB against the sample nearest to `age` seconds ago, if one is close enough.
    func change(of availableGB: Double, since age: TimeInterval, tolerance: TimeInterval, now: TimeInterval) -> Double? {
        let target = now - age
        guard let nearest = points.min(by: { abs($0.time - target) < abs($1.time - target) }),
              abs(nearest.time - target) <= tolerance else { return nil }
        return availableGB - nearest.value
    }

    /// Lines for the menu, e.g. ("Since yesterday", "12.0 GB less").
    func trend(availableGB: Double, now: TimeInterval) -> [(String, String)] {
        var rows: [(String, String)] = []
        if let day = change(of: availableGB, since: 86_400, tolerance: 6 * 3600, now: now) {
            rows.append(("Since yesterday", Self.describe(day)))
        }
        if let week = change(of: availableGB, since: 7 * 86_400, tolerance: 86_400, now: now) {
            rows.append(("Since last week", Self.describe(week)))
        }
        if rows.isEmpty {
            if let first = points.first, now - first.time >= Self.interval {
                rows.append(("Since \(Int((now - first.time) / 3600)) h ago", Self.describe(availableGB - first.value)))
            } else {
                rows.append(("Trend", "Collecting data"))
            }
        }
        return rows
    }

    static func describe(_ change: Double) -> String {
        if abs(change) < 0.1 { return "No change" }
        return String(format: "%.1f GB %@", abs(change), change < 0 ? "less" : "more")
    }
}
