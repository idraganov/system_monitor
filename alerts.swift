import Foundation

/// Decides when a metric that is in the critical range should send a notification.
///
/// - The value must stay critical for `sustain` seconds, so a short spike sends nothing.
/// - One problem sends one alert. The next alert is possible only after the metric
///   has been out of the critical range for `rearmDelay` seconds.
struct AlertTracker {
    static let rearmDelay: TimeInterval = 300
    static let retryDelay: TimeInterval = 300

    private var criticalSince: TimeInterval?
    private var clearSince: TimeInterval?
    private var retryAt: TimeInterval = 0
    private var hasAlerted = false

    /// Call once for every new reading. `now` is a monotonic time in seconds.
    /// Returns true when an alert should be sent.
    mutating func update(isCritical: Bool, now: TimeInterval, sustain: TimeInterval) -> Bool {
        guard isCritical else {
            criticalSince = nil
            if hasAlerted {
                let since = clearSince ?? now
                clearSince = since
                if now - since >= Self.rearmDelay {
                    hasAlerted = false
                    clearSince = nil
                }
            }
            return false
        }
        clearSince = nil
        let since = criticalSince ?? now
        criticalSince = since
        return !hasAlerted && now >= retryAt && now - since >= sustain
    }

    mutating func markSent() {
        hasAlerted = true
    }

    /// The system did not accept the notification: try again later if the problem is still there.
    mutating func markFailed(now: TimeInterval) {
        hasAlerted = false
        retryAt = now + Self.retryDelay
    }
}
