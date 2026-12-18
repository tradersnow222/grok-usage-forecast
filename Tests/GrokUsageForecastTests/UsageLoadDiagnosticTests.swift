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

    func testUnmatchedDebugIncludesSchemaAndUsageSection() throws {
        let json = """
        {
          "billingCycleStart": 1787040553000,
          "displayMessage": "You've used 76% of your included usage",
          "email": "person@example.com",
          "token": "super-secret-value",
          "enabled": true,
          "planUsage": { "used": 1516, "limit": 2000 },
          "autoBucketModels": ["grok"]
        }
        """
        let summary = try XCTUnwrap(UsageLoadDiagnostic.schemaSummary(of: Data(json.utf8)))
        XCTAssertTrue(summary.contains("billingCycleStart: number"))
        XCTAssertTrue(summary.contains("planUsage: { limit: number, used: number }"))
        XCTAssertTrue(summary.contains("autoBucketModels: array of string"))
        XCTAssertTrue(summary.contains("enabled: bool"))
        XCTAssertTrue(summary.contains("displayMessage: string"))
        XCTAssertFalse(summary.contains("super-secret-value"))
        XCTAssertFalse(summary.contains("person@example.com"))
        XCTAssertFalse(summary.contains("1516"))
        XCTAssertFalse(summary.contains("You've used"))

        let page = """
        Skip to content
        Search
        Usage & Billing
        API keys
        You're out of credits
        Usage & Billing
        Requests, tokens and spend across this workspace.
        Date range
        Dec 1 \u{2013} 17, 2026 (UTC)
        Weekly
        64%
        cookie=session-token
        """
        let section = UsageLoadDiagnostic.usageSection(in: page)
        XCTAssertTrue(section.hasPrefix("Usage & Billing"))
        XCTAssertTrue(section.contains("Weekly"))
        XCTAssertTrue(section.contains("64%"))
        XCTAssertFalse(section.contains("Skip to content"))

        let diagnostic = UsageLoadDiagnostic(
            outcome: "Waiting for usage",
            httpStatus: 200,
            urlHost: "grok.com",
            urlPath: "/dashboard/usage",
            payloadCount: 51,
            domTextLength: page.count,
            notes: ["held parse until dashboard"],
            domSample: section,
            payloadSchemas: ["/dashboard/api/dashboard/get-current-period-usage \(summary)"]
        )
        let text = diagnostic.debugText()
        XCTAssertTrue(text.contains("schemas:"))
        XCTAssertTrue(text.contains("billingCycleStart: number"))
        XCTAssertTrue(text.contains("planUsage: { limit: number, used: number }"))
        XCTAssertTrue(text.contains("Weekly"))
        XCTAssertFalse(text.contains("Skip to content"))
        XCTAssertFalse(text.contains("super-secret-value"))
        XCTAssertFalse(text.contains("person@example.com"))
        XCTAssertFalse(text.contains("session-token"))
        XCTAssertFalse(text.contains("1516"))

        let settled = diagnostic.withOutcome("Parsed usage response")
        XCTAssertFalse(settled.debugText().contains("schemas:"))
    }

    func testSchemaSummaryCapsDepthAndSizeAndRedactsIdentifierKeys() throws {
        let nested = """
        {"a":{"b":{"c":{"d":{"e":{"secretLeaf":1}}}}}}
        """
        let deep = try XCTUnwrap(UsageLoadDiagnostic.schemaSummary(of: Data(nested.utf8)))
        XCTAssertFalse(deep.contains("secretLeaf"))
        XCTAssertTrue(deep.contains("object"))

        let identified = """
        {
          "550e8400-e29b-41d4-a716-446655440000": { "name": "string" },
          "abcdef0123456789": 1,
          "9081726354": true,
          "id": "keep-the-word",
          "billingCycleStart": 1787040553000,
          "planUsage": { "deadbeefdeadbeefdeadbeef": 2 }
        }
        """
        let summary = try XCTUnwrap(UsageLoadDiagnostic.schemaSummary(of: Data(identified.utf8)))
        XCTAssertFalse(summary.contains("550e8400-e29b-41d4-a716-446655440000"))
        XCTAssertFalse(summary.contains("abcdef0123456789"))
        XCTAssertFalse(summary.contains("9081726354"))
        XCTAssertFalse(summary.contains("deadbeefdeadbeefdeadbeef"))
        XCTAssertTrue(summary.contains("[id]:"))
        XCTAssertTrue(summary.contains("id: string"))
        XCTAssertTrue(summary.contains("billingCycleStart: number"))
        XCTAssertFalse(summary.contains("keep-the-word"))

        var wide: [String: Any] = [:]
        for index in 0..<30 {
            let key = String(format: "field-%02d-%@", index, String(repeating: "x", count: 24))
            wide[key] = "value"
        }
        wide["zzzz-tail-marker"] = 1
        let wideData = try JSONSerialization.data(withJSONObject: wide)
        let wideSummary = try XCTUnwrap(UsageLoadDiagnostic.schemaSummary(of: wideData))
        XCTAssertFalse(wideSummary.contains("zzzz-tail-marker"))
        XCTAssertLessThanOrEqual(wideSummary.count, 403)
        XCTAssertTrue(wideSummary.contains("..."))
    }

    func testUsageSectionFallsForwardToWeeklyWhenHeadingIsFar() {
        let gap = String(repeating: "x", count: 600)
        let page = "Usage & Billing\n\(gap)\nWeekly\n12%"
        let section = UsageLoadDiagnostic.usageSection(in: page)
        XCTAssertTrue(section.hasPrefix("Weekly"))
        XCTAssertTrue(section.contains("12%"))
        XCTAssertFalse(section.hasPrefix("Usage & Billing"))
    }
}
