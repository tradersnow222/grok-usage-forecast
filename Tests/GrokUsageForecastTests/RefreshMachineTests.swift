import XCTest
import GrokUsageForecast

final class RefreshMachineTests: XCTestCase {
    func testJitterStaysWithinFifteenPercent() {
        let interval: TimeInterval = 300
        let low = RefreshMachine.scheduledDelay(interval: interval, unit: 0)
        let mid = RefreshMachine.scheduledDelay(interval: interval, unit: 0.5)
        let high = RefreshMachine.scheduledDelay(interval: interval, unit: 0.999999)
        XCTAssertEqual(low, interval * 0.85, accuracy: 0.001)
        XCTAssertEqual(mid, interval, accuracy: 0.001)
        XCTAssertGreaterThan(high, interval * 1.14)
        XCTAssertLessThan(high, interval * 1.15)
        XCTAssertLessThan(low, mid)
        XCTAssertLessThan(mid, high)
    }

    func testServerErrorBackoffCapsAtFifteenMinutes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var limited = RefreshMachine(now: now, interval: .default, unit: 0.5)
        limited.recordRateLimited(at: now, unit: 0)
        guard case .backingOff(let limitedUntil, let limitedAttempt) = limited.phase else {
            return XCTFail("429 enters backoff")
        }
        XCTAssertEqual(limitedAttempt, 1)
        XCTAssertEqual(limitedUntil.timeIntervalSince(now), 60 * 0.85, accuracy: 0.001)
        XCTAssertGreaterThan(limitedUntil.timeIntervalSince(now), 30)
        XCTAssertLessThanOrEqual(limitedUntil.timeIntervalSince(now), RefreshMachine.backoffCap)

        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        for _ in 0..<6 {
            machine.recordServerError(at: now, unit: 0.5)
        }
        guard case .backingOff(let until, let attempt) = machine.phase else {
            return XCTFail("5xx enters backoff")
        }
        XCTAssertGreaterThanOrEqual(attempt, 3)
        XCTAssertEqual(until.timeIntervalSince(now), RefreshMachine.backoffCap, accuracy: 0.001)
        XCTAssertLessThanOrEqual(until.timeIntervalSince(now), 15 * 60)
    }

    func testOtherFailureDuringBackoffKeepsBackingOff() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordRateLimited(at: now, unit: 0.5)
        machine.recordFailure(at: now, unit: 0.5)
        guard case .backingOff(_, let attempt) = machine.phase else {
            return XCTFail("a failure during backoff should stay in backoff")
        }
        XCTAssertEqual(attempt, 2)
    }

    func testOtherFailureUsesRegularSchedule() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordFailure(at: now, unit: 0.5)
        guard case .scheduled(let when) = machine.phase else {
            return XCTFail("other failures stay on the regular schedule")
        }
        XCTAssertEqual(when.timeIntervalSince(now), 30, accuracy: 0.001)
    }

    func testSleepPausesUntilSingleWakeRefresh() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordSleep()
        XCTAssertEqual(machine.phase, .pausedSleep)
        machine.recordWake(at: now, unit: 0)
        guard case .scheduled(let when) = machine.phase else {
            return XCTFail("wake schedules one refresh")
        }
        XCTAssertEqual(when.timeIntervalSince(now), 0.85, accuracy: 0.001)
    }

    func testLockPausesUntilSingleUnlockRefresh() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordScreenLock()
        XCTAssertEqual(machine.phase, .pausedLocked)
        machine.recordScreenUnlock(at: now, unit: 0)
        guard case .scheduled(let when) = machine.phase else {
            return XCTFail("unlock schedules one refresh")
        }
        XCTAssertEqual(when.timeIntervalSince(now), 0.85, accuracy: 0.001)
    }

    func testManualRefreshClearsBackoff() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordRateLimited(at: now, unit: 0.5)
        guard case .backingOff = machine.phase else {
            return XCTFail("429 enters backoff")
        }
        machine.clearBackoff(at: now)
        guard case .scheduled(let when) = machine.phase else {
            return XCTFail("manual refresh leaves the regular schedule")
        }
        XCTAssertEqual(when, now)
    }

    func testNotModifiedIsSuccessWithoutClearingValidators() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        machine.recordSuccess(
            at: now,
            unit: 0.5,
            statusCode: 200,
            etag: "abc",
            lastModified: "Wed, 16 Dec 2026 00:00:00 GMT"
        )
        machine.recordSuccess(at: now, unit: 0, statusCode: 304)
        XCTAssertEqual(machine.lastETag, "abc")
        XCTAssertEqual(machine.lastModified, "Wed, 16 Dec 2026 00:00:00 GMT")
        guard case .scheduled(let when) = machine.phase else {
            return XCTFail("304 schedules the next refresh")
        }
        XCTAssertEqual(when.timeIntervalSince(now), 30 * 0.85, accuracy: 0.001)
    }
}
