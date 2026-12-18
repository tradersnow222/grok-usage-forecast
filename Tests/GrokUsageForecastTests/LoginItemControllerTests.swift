import XCTest
import GrokUsageForecast

final class LoginItemControllerTests: XCTestCase {
    func testEnableReadsActualStatus() {
        let service = FakeLoginItems()
        let result = LoginItemController.apply(turningOn: true, to: service)
        XCTAssertTrue(result.isOn)
        XCTAssertNil(result.note)
        XCTAssertTrue(service.isEnabled)
        XCTAssertEqual(service.registerCount, 1)
        XCTAssertEqual(service.unregisterCount, 0)
    }

    func testDisableReadsActualStatus() {
        let service = FakeLoginItems()
        service.isEnabled = true
        let result = LoginItemController.apply(turningOn: false, to: service)
        XCTAssertFalse(result.isOn)
        XCTAssertNil(result.note)
        XCTAssertFalse(service.isEnabled)
        XCTAssertEqual(service.unregisterCount, 1)
    }

    func testFailureRevertsToggleAndShowsNote() {
        let service = FakeLoginItems()
        service.isEnabled = false
        service.error = LoginItemTestError.rejected
        let result = LoginItemController.apply(turningOn: true, to: service)
        XCTAssertFalse(result.isOn)
        XCTAssertEqual(result.note, LoginItemController.failureNote)
        XCTAssertFalse(service.isEnabled)
        XCTAssertFalse(result.note?.contains("—") ?? true)
        XCTAssertFalse(result.note?.contains("–") ?? true)
    }

    func testSuccessfulRegisterThatIsNotEnabledDoesNotClaimOn() {
        let service = FakeLoginItems()
        service.reportsEnabledAfterRegister = false
        let result = LoginItemController.apply(turningOn: true, to: service)
        XCTAssertFalse(result.isOn)
        XCTAssertNil(result.note)
        XCTAssertFalse(service.isEnabled)
    }
}

private final class FakeLoginItems: LoginItemRegistering {
    var isEnabled = false
    var error: Error?
    var reportsEnabledAfterRegister = true
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0

    func register() throws {
        registerCount += 1
        if let error { throw error }
        if reportsEnabledAfterRegister {
            isEnabled = true
        }
    }

    func unregister() throws {
        unregisterCount += 1
        if let error { throw error }
        isEnabled = false
    }
}

private enum LoginItemTestError: Error {
    case rejected
}
