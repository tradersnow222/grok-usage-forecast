import XCTest
import GrokUsageForecast

final class UsageParserTests: XCTestCase {
    /// Fixture JSON lives only in this test target.
    private let fixtureJSON = """
    {
      "usagePercent": 64,
      "billingCycleStart": "2026-12-01T00:00:00Z",
      "billingCycleEnd": "2027-01-01T00:00:00Z"
    }
    """

    func testEmptyInputIsNil() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UsageParser.parseJSON(Data(), now: now))
        XCTAssertNil(UsageParser.parseJSON(Data("{}".utf8), now: now))
        XCTAssertNil(UsageParser.parseJSON(Data("[]".utf8), now: now))
        XCTAssertNil(UsageParser.parseHTML("", now: now))
        XCTAssertNil(UsageParser.parseHTML("   ", now: now))
        XCTAssertNil(UsageParser.parseHTML("<html><body>No usage yet</body></html>", now: now))
    }

    func testFixtureJSONParsesUsageAndCycle() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let parsed = UsageParser.parseJSON(Data(fixtureJSON.utf8), now: now)
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-01T00:00:00Z"))
        let reset = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-01T00:00:00Z"))
        XCTAssertEqual(parsed?.usagePercent, 64)
        XCTAssertEqual(parsed?.cycleStart, start)
        XCTAssertEqual(parsed?.cycleReset, reset)
    }

    func testPlanUsedAndLimitBeatsUnrelatedRequestBucket() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {
          "gpt-4": { "numRequests": 10, "maxRequestUsage": 500 },
          "billingCycleStart": "2026-12-01T00:00:00Z",
          "billingCycleEnd": "2027-01-01T00:00:00Z",
          "individualUsage": { "plan": { "used": 800, "limit": 1000 } }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 80, accuracy: 0.001)
        XCTAssertNotNil(parsed.cycleStart)
        XCTAssertNotNil(parsed.cycleReset)
    }

    func testUsedPercentAndResetAt() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        { "weeklyUsage": { "usedPercent": 42, "resetAt": "2026-12-24T00:00:00Z" } }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 42, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, ISO8601DateFormatter().date(from: "2026-12-24T00:00:00Z"))
    }

    func testBareUsedAndLimitIsIgnored() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = "{ \"used\": 1, \"limit\": 2 }"
        XCTAssertNil(UsageParser.parseJSON(Data(json.utf8), now: now))
    }

    func testVisibleUsageSentenceAndResetDate() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = "<div>You've used 42% of your included Grok usage. Resets on February 2, 2027.</div>"
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 42, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, UsageParserTests.human("February 2, 2027"))
    }

    func testSplitSpanPercent() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = "<p>Included usage <span>7</span> <span>9</span> <span>% of plan</span></p>"
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 79, accuracy: 0.001)
    }

    func testIncludedRatio() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let text = "Included usage 1,200 of 2,000 this cycle."
        let parsed = try XCTUnwrap(UsageParser.parseHTML(text, now: now))
        XCTAssertEqual(parsed.usagePercent, 60, accuracy: 0.001)
    }

    func testBillingDatesAsISOAndEpoch() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {
          "planUsage": { "includedSpend": 386, "limit": 2000 },
          "billingCycleStart": "2026-12-01T00:00:00.000Z",
          "billingCycleEnd": 1798761600
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 19.3, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleStart, ISO8601DateFormatter().date(from: "2026-12-01T00:00:00Z"))
        XCTAssertEqual(parsed.cycleReset, Date(timeIntervalSince1970: 1_798_761_600))
        let window = CycleWindow.resolve(start: parsed.cycleStart, reset: parsed.cycleReset, now: now)
        XCTAssertEqual(window?.start, parsed.cycleStart)
        XCTAssertEqual(window?.reset, parsed.cycleReset)
    }

    func testResetPhrasesResolveAWindow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 18, minute: 12))!

        let hours = try XCTUnwrap(UsageParser.parseHTML("Included usage 19.3%. Resets in 6 hours", now: now))
        XCTAssertEqual(hours.usagePercent, 19.3, accuracy: 0.001)
        XCTAssertEqual(hours.cycleReset, now.addingTimeInterval(6 * 3_600))
        XCTAssertNotNil(CycleWindow.resolve(start: hours.cycleStart, reset: hours.cycleReset, now: now))

        let mixed = try XCTUnwrap(UsageParser.parseHTML("Grok usage 19.3%. Resets in 2 hours 15 minutes", now: now))
        XCTAssertEqual(mixed.cycleReset, now.addingTimeInterval(2 * 3_600 + 15 * 60))

        let monthDay = try XCTUnwrap(UsageParser.parseHTML("Included usage 19.3%. Resets Dec 24", now: now, calendar: calendar))
        let dec24 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        XCTAssertEqual(monthDay.cycleReset, dec24)
        XCTAssertNotNil(CycleWindow.resolve(start: monthDay.cycleStart, reset: monthDay.cycleReset, now: now))

        let weekday = try XCTUnwrap(UsageParser.parseHTML("Grok usage 19.3%. Resets Mon", now: now, calendar: calendar))
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
        XCTAssertEqual(weekday.cycleReset, monday)
        XCTAssertEqual(
            CycleWindow.resolve(start: weekday.cycleStart, reset: weekday.cycleReset, now: now)?.reset,
            monday
        )
    }

    func testResetInDays() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let text = "Grok usage 15%. Resets in 12 days."
        let parsed = try XCTUnwrap(UsageParser.parseHTML(text, now: now))
        XCTAssertEqual(parsed.usagePercent, 15, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, now.addingTimeInterval(12 * 86_400))
    }

    func testEmbeddedNextData() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = """
        <html><script id="__NEXT_DATA__" type="application/json">{"usagePercent":55,"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z"}</script></html>
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 55, accuracy: 0.001)
        XCTAssertNotNil(parsed.cycleStart)
    }

    func testUnrelatedPercentIsIgnored() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UsageParser.parseHTML("<p>Save 100% today</p>", now: now))
    }

    func testCurrentPeriodUsagePrefersIncludedSpendAndEpochStrings() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {
          "autoBucketModels": ["default", "grok-4.5"],
          "autoModelSelectedDisplayMessage": "You've used 3% of your included total usage",
          "billingCycleStart": "1787040553000",
          "billingCycleEnd": "1789718953000",
          "displayMessage": "You've used 76% of your included usage",
          "displayThreshold": 200,
          "planUsage": {
            "totalSpend": 4000,
            "includedSpend": 1516,
            "bonusSpend": 2484,
            "limit": 2000,
            "autoPercentUsed": 3.297777777777778,
            "apiPercentUsed": 0.7111111111111111,
            "totalPercentUsed": 3.062626262626263
          }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 75.8, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleStart, Date(timeIntervalSince1970: 1_787_040_553))
        XCTAssertEqual(parsed.cycleReset, Date(timeIntervalSince1970: 1_789_718_953))
    }

    func testNestedPlanBeatsOnDemandAndWeekly() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {
          "billingCycleStart": 1787040553000,
          "billingCycleEnd": 1789718953000,
          "individualUsage": {
            "plan": { "used": 800, "limit": 1000 },
            "onDemand": { "used": 50, "limit": 500 },
            "weekly": { "used": 10, "limit": 100 }
          }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 80, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleStart, Date(timeIntervalSince1970: 1_787_040_553))
        XCTAssertEqual(parsed.cycleReset, Date(timeIntervalSince1970: 1_789_718_953))
    }

    func testOnDemandAndWeeklyParseWhenTheyAreTheOnlyUsage() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let onDemand = """
        { "onDemand": { "used": 25, "limit": 100 } }
        """
        let weekly = """
        { "weekly": { "used": 10, "limit": 40 } }
        """
        let demand = try XCTUnwrap(UsageParser.parseJSON(Data(onDemand.utf8), now: now))
        let week = try XCTUnwrap(UsageParser.parseJSON(Data(weekly.utf8), now: now))
        XCTAssertEqual(demand.usagePercent, 25, accuracy: 0.001)
        XCTAssertEqual(week.usagePercent, 25, accuracy: 0.001)
    }

    func testWeeklyResetBeatsMonthlyBillingCycleEnd() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 14, minute: 9))!
        let dec24 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 14, minute: 9))!
        let dec31 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        let json = """
        {
          "usagePercent": 23.3,
          "billingCycleStart": "2026-12-01T00:00:00Z",
          "billingCycleEnd": "2026-12-31T00:00:00Z",
          "weeklyResetAt": "2026-12-24T14:09:00Z"
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 23.3, accuracy: 0.001)
        XCTAssertEqual(parsed.resetRank, .weekly)
        XCTAssertEqual(parsed.cycleReset, dec24)
        XCTAssertNotEqual(parsed.cycleReset, dec31)
        XCTAssertNil(parsed.cycleStart)
        let window = try XCTUnwrap(CycleWindow.resolve(start: parsed.cycleStart, reset: parsed.cycleReset, now: now))
        XCTAssertEqual(window.reset, dec24)
        XCTAssertLessThanOrEqual(window.reset.timeIntervalSince(window.start), CycleWindow.weeklyCutoff)

        let nested = """
        {
          "usagePercent": 23.3,
          "billingCycleEnd": "2026-12-31T00:00:00Z",
          "quota": { "usageResetAt": "2026-12-24T14:09:00Z" }
        }
        """
        let fromQuota = try XCTUnwrap(UsageParser.parseJSON(Data(nested.utf8), now: now))
        XCTAssertEqual(fromQuota.cycleReset, dec24)
        XCTAssertEqual(fromQuota.resetRank, .weekly)
    }

    func testDomWeeklyPhraseBeatsMonthlyBillingCycleEnd() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 14, minute: 9))!
        let dec24 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        let dec17 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17))!
        let dec31 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        let html = """
        <div>Weekly usage limit 23.3% used. Resets in 6 days. Dec 17 - Dec 24</div>
        <script type="application/json">{"usagePercent":23.3,"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2026-12-31T00:00:00Z"}</script>
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now, calendar: calendar))
        XCTAssertEqual(parsed.usagePercent, 23.3, accuracy: 0.001)
        XCTAssertEqual(parsed.resetRank, .weekly)
        XCTAssertEqual(parsed.cycleStart, dec17)
        XCTAssertEqual(parsed.cycleReset, dec24)
        XCTAssertNotEqual(parsed.cycleReset, dec31)

        let enDash = """
        <div>Weekly usage limit 23.3% used. Resets in 6 days. Dec 17 \u{2013} Dec 24</div>
        <script type="application/json">{"usagePercent":23.3,"billingCycleEnd":"2026-12-31T00:00:00Z"}</script>
        """
        let dashed = try XCTUnwrap(UsageParser.parseHTML(enDash, now: now, calendar: calendar))
        XCTAssertEqual(dashed.cycleReset, dec24)
        XCTAssertEqual(dashed.resetRank, .weekly)
        XCTAssertNotEqual(dashed.cycleReset, dec31)

        let phraseOnly = """
        <div>Weekly usage limit 23.3% used. Resets in 6 days.</div>
        <script type="application/json">{"usagePercent":23.3,"billingCycleEnd":"2026-12-31T00:00:00Z"}</script>
        """
        let phrase = try XCTUnwrap(UsageParser.parseHTML(phraseOnly, now: now))
        XCTAssertEqual(phrase.resetRank, .weekly)
        XCTAssertEqual(phrase.cycleReset, now.addingTimeInterval(6 * 86_400))
        XCTAssertNotEqual(phrase.cycleReset, dec31)
    }

    func testWeekRangeCrossesNewYearWithoutJumpingAhead() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dec30 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!
        let jan2 = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!
        let end = calendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
        let html = "<div>Weekly usage limit 23.3% used. Dec 29 - Jan 5</div>"
        let onDec30 = try XCTUnwrap(UsageParser.parseHTML(html, now: dec30, calendar: calendar))
        XCTAssertEqual(onDec30.resetRank, .weekly)
        XCTAssertEqual(onDec30.cycleStart, start)
        XCTAssertEqual(onDec30.cycleReset, end)
        let onJan2 = try XCTUnwrap(UsageParser.parseHTML(html, now: jan2, calendar: calendar))
        XCTAssertEqual(onJan2.resetRank, .weekly)
        XCTAssertEqual(onJan2.cycleStart, start)
        XCTAssertEqual(onJan2.cycleReset, end)

        let nextYearStart = calendar.date(from: DateComponents(year: 2027, month: 12, day: 17))!
        let nextYearEnd = calendar.date(from: DateComponents(year: 2027, month: 12, day: 24))!
        let stale = """
        <div>Weekly usage limit 10% used. Dec 17 - Dec 24</div>
        <script type="application/json">{"usagePercent":10,"billingCycleEnd":"2027-01-31T00:00:00Z"}</script>
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(stale, now: jan2, calendar: calendar))
        XCTAssertNotEqual(parsed.cycleStart, nextYearStart)
        XCTAssertNotEqual(parsed.cycleReset, nextYearEnd)
        XCTAssertEqual(parsed.resetRank, .monthly)
        XCTAssertEqual(parsed.cycleReset, calendar.date(from: DateComponents(year: 2027, month: 1, day: 31)))
    }

    func testShortWindowResetBeatsMonthlyPeriodEnd() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-18T14:09:00Z")!
        let dec24 = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z"))
        let json = """
        {
          "usagePercent": 23.3,
          "periodEnd": "2026-12-31T00:00:00Z",
          "windowEnd": "2026-12-24T14:09:00Z"
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.cycleReset, dec24)
        XCTAssertEqual(parsed.resetRank, .shortWindow)
    }

    func testDateOnlyRangeStaysOnLosAngelesCalendar() throws {
        let calendar = losAngelesCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
        let html = "<div>Weekly usage limit 23.3% used. Dec 17 - Dec 24</div>"
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now, calendar: calendar))
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        XCTAssertEqual(parsed.cycleStart, start)
        XCTAssertEqual(parsed.cycleReset, end)
        XCTAssertEqual(calendar.component(.day, from: parsed.cycleStart!), 17)
        XCTAssertEqual(calendar.component(.day, from: parsed.cycleReset!), 24)
        XCTAssertEqual(calendar.component(.hour, from: parsed.cycleStart!), 0)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let utcMidnight = utc.date(from: DateComponents(year: 2026, month: 12, day: 17))!
        XCTAssertNotEqual(parsed.cycleStart, utcMidnight)
        XCTAssertEqual(calendar.component(.day, from: utcMidnight), 16)

        let phrase = try XCTUnwrap(
            UsageParser.parseHTML("Included usage 19.3%. Resets Dec 24", now: now, calendar: calendar)
        )
        XCTAssertEqual(phrase.cycleReset, end)
    }

    func testNewYearRangeStaysOnLosAngelesCalendar() throws {
        let calendar = losAngelesCalendar()
        let dec30 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!
        let jan2 = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!
        let end = calendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
        let html = "<div>Weekly usage limit 23.3% used. Dec 29 - Jan 5</div>"
        let onDec30 = try XCTUnwrap(UsageParser.parseHTML(html, now: dec30, calendar: calendar))
        XCTAssertEqual(onDec30.resetRank, .weekly)
        XCTAssertEqual(onDec30.cycleStart, start)
        XCTAssertEqual(onDec30.cycleReset, end)
        XCTAssertEqual(calendar.component(.day, from: onDec30.cycleStart!), 29)
        XCTAssertEqual(calendar.component(.month, from: onDec30.cycleStart!), 12)
        XCTAssertEqual(calendar.component(.day, from: onDec30.cycleReset!), 5)
        XCTAssertEqual(calendar.component(.month, from: onDec30.cycleReset!), 1)
        let onJan2 = try XCTUnwrap(UsageParser.parseHTML(html, now: jan2, calendar: calendar))
        XCTAssertEqual(onJan2.cycleStart, start)
        XCTAssertEqual(onJan2.cycleReset, end)
    }

    func testExactWeeklyTimestampBeatsDateOnlyPhrase() throws {
        let calendar = losAngelesCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
        let html = """
        <div>Weekly usage limit 23.3% used. Dec 17 - Dec 24</div>
        <script type="application/json">{"usagePercent":23.3,"weeklyResetAt":"2026-12-24T14:09:00Z"}</script>
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now, calendar: calendar))
        let exact = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z"))
        let localMidnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        XCTAssertEqual(parsed.cycleReset, exact)
        XCTAssertEqual(parsed.resetRank, .weekly)
        XCTAssertNotEqual(parsed.cycleReset, localMidnight)
        XCTAssertEqual(calendar.component(.hour, from: parsed.cycleReset!), 6)
        XCTAssertEqual(calendar.component(.minute, from: parsed.cycleReset!), 9)
        XCTAssertEqual(calendar.component(.day, from: parsed.cycleReset!), 24)
    }

    func testGrokDashboardUsageDomWeeklyBar() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = """
        Skip to content
        Search
        Overview
        Usage & Billing
        API keys
        You're out of credits
        Usage & Billing
        Requests, tokens and spend across this workspace.
        Date range
        Dec 1 \u{2013} 17, 2026 (UTC)
        Weekly
        64%
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 64, accuracy: 0.001)
    }

    private func losAngelesCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private static func human(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.date(from: text)
    }
}
