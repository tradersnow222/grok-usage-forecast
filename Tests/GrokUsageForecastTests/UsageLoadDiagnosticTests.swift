import XCTest
import GrokUsageForecast

final class UsageLoadDiagnosticTests: XCTestCase {
    func testEmptyStatusLine() {
        XCTAssertEqual(UsageLoadDiagnostic().statusLine, "Usage has not loaded yet.")
    }

    func testStatusLineJoinsPublicFields() {
        let diagnostic = UsageLoadDiagnostic(
            outcome: "No usage percent in the dashboard text",
            httpStatus: 200,
            urlPath: "/dashboard/usage",
            payloadCount: 2
        )
        XCTAssertEqual(
            diagnostic.statusLine,
            "HTTP 200 · /dashboard/usage · No usage percent in the dashboard text · 2 responses"
        )
    }

    func testDebugTextStripsSecrets() {
        let diagnostic = UsageLoadDiagnostic(
            outcome: "Waiting",
            urlHost: "cursor.com",
            urlPath: "/api/usage?token=abc",
            notes: ["user@example.com bearer abc.def token=secret-value"],
            domSample: "cookie=session-token"
        )
        let text = diagnostic.debugText()
        XCTAssertFalse(text.contains("user@example.com"))
        XCTAssertFalse(text.contains("token=abc"))
        XCTAssertFalse(text.contains("bearer abc"))
        XCTAssertFalse(text.contains("secret-value"))
        XCTAssertFalse(text.contains("session-token"))
        XCTAssertTrue(text.contains("[redacted]"))
        XCTAssertTrue(text.contains("cursor.com/api/usage"))
    }

    func testSanitizeRedactsQuotedJSONAndSessionKeys() {
        let text = UsageLoadDiagnostic.sanitize(
            #"{"token": "json-secret", "session": "sess-value", "sid": "sid-value"} session=plain-session"#
        )
        XCTAssertFalse(text.contains("json-secret"))
        XCTAssertFalse(text.contains("sess-value"))
        XCTAssertFalse(text.contains("sid-value"))
        XCTAssertFalse(text.contains("plain-session"))
        XCTAssertTrue(text.contains("[redacted]"))
    }

    func testSanitizeLeavesWordsContainingSidAlone() {
        let text = UsageLoadDiagnostic.sanitize("resident: Boise")
        XCTAssertEqual(text, "resident: Boise")
    }
}
