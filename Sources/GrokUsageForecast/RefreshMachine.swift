import Foundation

public struct RefreshMachine: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case scheduled(Date)
        case backingOff(until: Date, attempt: Int)
        case pausedSleep
        case pausedLocked
    }

    public private(set) var phase: Phase
    public private(set) var lastETag: String?
    public private(set) var lastModified: String?
    public let interval: RefreshInterval

    private var backoffAttempt: Int

    public static let backoffCap: TimeInterval = 15 * 60
    private static let immediateRefreshSeconds: TimeInterval = 1

    public init(now: Date, interval: RefreshInterval = .default, unit: Double = 0.5) {
        self.interval = interval
        self.backoffAttempt = 0
        self.phase = .scheduled(now.addingTimeInterval(Self.scheduledDelay(interval: interval.seconds, unit: unit)))
    }

    /// Maps a unit in 0..<1 onto about +/- 15% of the base interval.
    public static func jitterFactor(unit: Double) -> Double {
        let clamped = min(max(unit, 0), 0.999999)
        let centered = (clamped - 0.5) * 2
        return 1 + centered * 0.15
    }

    public static func scheduledDelay(interval: TimeInterval, unit: Double) -> TimeInterval {
        interval * jitterFactor(unit: unit)
    }

    /// Success, including HTTP 304, which does not imply a new snapshot.
    public mutating func recordSuccess(
        at now: Date,
        unit: Double,
        statusCode: Int = 200,
        etag: String? = nil,
        lastModified: String? = nil
    ) {
        backoffAttempt = 0
        let isNotModified = statusCode == 304
        if !isNotModified {
            if let etag { lastETag = etag }
            if let lastModified { self.lastModified = lastModified }
        }
        scheduleNext(at: now, unit: unit)
    }

    public mutating func recordRateLimited(at now: Date, unit: Double) {
        enterBackoff(at: now, unit: unit)
    }

    public mutating func recordServerError(at now: Date, unit: Double) {
        enterBackoff(at: now, unit: unit)
    }

    public mutating func recordFailure(at now: Date, unit: Double) {
        if case .backingOff = phase {
            enterBackoff(at: now, unit: unit)
            return
        }
        scheduleNext(at: now, unit: unit)
    }

    public mutating func recordSleep() {
        phase = .pausedSleep
    }

    public mutating func recordWake(at now: Date, unit: Double) {
        backoffAttempt = 0
        scheduleImmediate(at: now, unit: unit)
    }

    public mutating func recordScreenLock() {
        phase = .pausedLocked
    }

    public mutating func recordScreenUnlock(at now: Date, unit: Double) {
        backoffAttempt = 0
        scheduleImmediate(at: now, unit: unit)
    }

    /// Manual refresh must not stay stuck behind a backoff timer.
    public mutating func clearBackoff(at now: Date) {
        backoffAttempt = 0
        if case .scheduled = phase {
            return
        }
        phase = .scheduled(now)
    }

    private mutating func scheduleNext(at now: Date, unit: Double) {
        let delay = Self.scheduledDelay(interval: interval.seconds, unit: unit)
        phase = .scheduled(now.addingTimeInterval(delay))
    }

    private mutating func scheduleImmediate(at now: Date, unit: Double) {
        let delay = Self.scheduledDelay(interval: Self.immediateRefreshSeconds, unit: unit)
        phase = .scheduled(now.addingTimeInterval(delay))
    }

    private mutating func enterBackoff(at now: Date, unit: Double) {
        backoffAttempt += 1
        // First retry waits twice the base cadence so 429/5xx is slower than the 30s schedule.
        let multiplier = pow(2, Double(backoffAttempt))
        let exponential = interval.seconds * multiplier
        let jittered = exponential * Self.jitterFactor(unit: unit)
        let delay = min(Self.backoffCap, jittered)
        phase = .backingOff(until: now.addingTimeInterval(delay), attempt: backoffAttempt)
    }
}
