import Foundation
import XCTest
@testable import GrokUsageForecast

final class SavedCycleRestoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testUnverifiedSavedCycleIsNotRestored() {
        let start = now.addingTimeInterval(-2 * 86_400)
        let reset = now.addingTimeInterval(5 * 86_400)
        XCTAssertNil(SavedCycleRestore.restored(verified: false, start: start, reset: reset, now: now))
    }

    func testVerifiedCurrentCycleIsRestored() {
        let start = now.addingTimeInterval(-2 * 86_400)
        let reset = now.addingTimeInterval(5 * 86_400)
        XCTAssertEqual(
            SavedCycleRestore.restored(verified: true, start: start, reset: reset, now: now),
            CycleWindow(start: start, reset: reset)
        )
    }

    func testVerifiedCycleThatAlreadyResetIsNotRestored() {
        let start = now.addingTimeInterval(-9 * 86_400)
        let reset = now.addingTimeInterval(-2 * 86_400)
        XCTAssertNil(SavedCycleRestore.restored(verified: true, start: start, reset: reset, now: now))
    }

    func testLiveWeeklyResetReplacesSavedMonthlyCycle() {
        let monthly = CycleWindow(
            start: now.addingTimeInterval(-20 * 86_400),
            reset: now.addingTimeInterval(10 * 86_400)
        )
        let weekly = CycleWindow(
            start: now.addingTimeInterval(-2 * 86_400),
            reset: now.addingTimeInterval(5 * 86_400)
        )
        XCTAssertFalse(CycleWindow.isWeekly(monthly))
        XCTAssertTrue(CycleWindow.isWeekly(weekly))
        XCTAssertEqual(SavedCycleRestore.preferred(saved: monthly, live: weekly, now: now), weekly)
        XCTAssertEqual(SavedCycleRestore.preferred(saved: weekly, live: monthly, now: now), weekly)
        XCTAssertFalse(SavedCycleRestore.shouldArchive(previous: monthly, next: weekly))
        let corrected = SnapshotHistory.transition(
            snapshots: [UsageSnapshot(recordedAt: now.addingTimeInterval(-86_400), usagePercent: 10)],
            archives: [],
            from: monthly,
            to: weekly,
            appending: UsageSnapshot(recordedAt: now, usagePercent: 23.3)
        )
        XCTAssertTrue(corrected.archives.isEmpty)
    }

    func testExpiredWeeklyDoesNotHideLiveCycle() {
        let expired = CycleWindow(
            start: now.addingTimeInterval(-8 * 86_400),
            reset: now.addingTimeInterval(-86_400)
        )
        let live = CycleWindow(
            start: now.addingTimeInterval(-86_400),
            reset: now.addingTimeInterval(20 * 86_400)
        )
        XCTAssertTrue(CycleWindow.isWeekly(expired))
        XCTAssertFalse(CycleWindow.isWeekly(live))
        XCTAssertEqual(SavedCycleRestore.preferred(saved: expired, live: live, now: now), live)
    }

    func testVerifiedCycleWithMissingOrInvalidDatesIsNotRestored() {
        let start = now.addingTimeInterval(-86_400)
        XCTAssertNil(SavedCycleRestore.restored(verified: true, start: start, reset: nil, now: now))
        XCTAssertNil(SavedCycleRestore.restored(verified: true, start: nil, reset: nil, now: now))
        XCTAssertNil(
            SavedCycleRestore.restored(
                verified: true,
                start: now.addingTimeInterval(86_400),
                reset: start,
                now: now
            )
        )
    }
}
