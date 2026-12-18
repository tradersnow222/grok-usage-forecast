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
