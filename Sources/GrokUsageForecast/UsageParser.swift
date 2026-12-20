import Foundation

public enum UsageParser {
    public static func parseJSON(_ data: Data, now: Date) -> ParsedDashboard? {
        guard !data.isEmpty, let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        var partial = PartialDashboard()
        walk(object, parent: nil, now: now, into: &partial)
        return partial.makeDashboard()
    }

    public static func parseHTML(_ html: String, now: Date, calendar: Calendar = .current) -> ParsedDashboard? {
        UsageText.parse(html: html, now: now, calendar: calendar)
    }

    public static func topLevelKeys(in data: Data) -> [String] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        return object.keys.sorted()
    }

    private struct Candidate {
        var percent: Double
        var score: Int
    }

    private struct ResetChoice {
        var date: Date
        var rank: ResetRank
    }

    private struct PartialDashboard {
        var best: Candidate?
        var sawUsageContext = false
        var weeklyStart: Date?
        var monthlyStart: Date?
        var resetChoice: ResetChoice?

        mutating func consider(percent: Double, score: Int) {
            guard percent.isFinite, percent >= 0, percent <= 10_000 else { return }
            if let best, score <= best.score { return }
            best = Candidate(percent: percent, score: score)
            sawUsageContext = true
        }

        mutating func considerStart(_ date: Date, weekly: Bool) {
            sawUsageContext = true
            if weekly {
                if weeklyStart == nil { weeklyStart = date }
            } else if monthlyStart == nil {
                monthlyStart = date
            }
        }

        /// A lower rank never overwrites a higher one. Same rank keeps the first date,
        /// unless that date has already passed and the new date is still ahead.
        mutating func considerReset(_ date: Date, rank: ResetRank, now: Date) {
            sawUsageContext = true
            if let resetChoice {
                if rank < resetChoice.rank { return }
                if rank == resetChoice.rank {
                    let replacePast = resetChoice.date <= now && date > now
                    if !replacePast { return }
                }
            }
            resetChoice = ResetChoice(date: date, rank: rank)
        }

        func makeDashboard() -> ParsedDashboard? {
            guard sawUsageContext, let best else { return nil }
            let rank = resetChoice?.rank ?? .none
            let start: Date?
            switch rank {
            case .weekly, .shortWindow:
                start = weeklyStart
            case .monthly:
                start = monthlyStart
            case .none:
                start = nil
            }
            return ParsedDashboard(
                usagePercent: best.percent,
                cycleStart: start,
                cycleReset: resetChoice?.date,
                resetRank: rank
            )
        }
    }

    private static let percentKeys: Set<String> = [
        "usagepercent", "percentused", "usagepercentage", "percentageused",
        "usedpercent", "usagepct", "percentusage", "grokusagepercent",
        "weeklyusagepercent", "includedusagepercent", "planusagepercent",
        "currentusagepercent", "totalusagepercent"
    ]
    private static let cycleStartKeys: Set<String> = [
        "billingcyclestart", "cyclestart", "periodstart", "startofmonth",
        "billingperiodstart", "weekstart", "currentperiodstart"
    ]
    private static let cycleResetKeys: Set<String> = [
        "billingcycleend", "cycleend", "cyclereset", "periodend", "resetat",
        "resetsat", "nextreset", "resetdate", "billingperiodend", "windowend",
        "weeklyresetat", "usageresetat", "nextresettimestamputc"
    ]
    private static let usedKeys: Set<String> = [
        "used", "numrequests", "numrequeststotal", "totalused",
        "totalspend", "spend", "spendcents", "amountused", "usedcents"
    ]
    private static let limitKeys: Set<String> = [
        "limit", "maxrequestusage", "maxusage", "limitcents", "budgetcents",
        "includedlimit", "usagelimit", "planlimit", "hardlimit", "maxspend"
    ]

    private static func walk(_ value: Any, parent: String?, now: Date, into partial: inout PartialDashboard) {
        if let list = value as? [Any] {
            for item in list {
                walk(item, parent: parent, now: now, into: &partial)
            }
            return
        }
        guard let object = value as? [String: Any] else { return }
        var used: Double?
        var limit: Double?
        var sawIncludedSpend = false
        var sawCentsLimit = false
        let context = contextScore(parent)
        for (rawKey, child) in object {
            let key = normalize(rawKey)
            if percentKeys.contains(key), let number = finiteNumber(child) {
                partial.consider(percent: number, score: 80 + context)
            } else if (key == "percent" || key == "percentage" || key == "pct"),
                      parentIndicatesUsage(parent),
                      let number = finiteNumber(child) {
                partial.consider(percent: number, score: 70 + context)
            } else if let date = date(from: child), let weekly = ResetKeyRank.startIsWeekly(key: key, parent: parent) {
                partial.considerStart(date, weekly: weekly)
            } else if key == "resetsinseconds" || key == "secondsuntilreset",
                      let seconds = finiteNumber(child), seconds > 0 {
                let rank: ResetRank = seconds <= CycleWindow.weeklyCutoff ? .weekly : .monthly
                partial.considerReset(now.addingTimeInterval(seconds), rank: rank, now: now)
            } else if let date = date(from: child),
                      let rank = ResetKeyRank.rank(key: key, parent: parent, date: date, now: now) {
                partial.considerReset(date, rank: rank, now: now)
            } else if key == "includedspend" {
                // Included spend is the plan allowance. totalSpend also counts bonus credits.
                if let number = finiteNumber(child) {
                    used = number
                    sawIncludedSpend = true
                }
            } else if usedKeys.contains(key) {
                if !sawIncludedSpend {
                    used = finiteNumber(child)
                }
            } else if limitKeys.contains(key) {
                limit = finiteNumber(child)
                sawCentsLimit = sawCentsLimit || key == "budgetcents" || key == "limitcents"
            }
            if indicatesUsage(key) {
                partial.sawUsageContext = true
            }
        }
        let legacyPair = object.keys.contains {
            let key = normalize($0)
            return key == "numrequests" || key == "maxrequestusage"
        }
        let objectContext = object.keys.contains { key in
            let normalized = normalize(key)
            return indicatesUsage(normalized) || percentKeys.contains(normalized)
                || cycleStartKeys.contains(normalized) || cycleResetKeys.contains(normalized)
        }
        // proto3 JSON omits a zero usedCents. A cents budget with no used amount is 0%.
        if used == nil, sawCentsLimit {
            used = 0
        }
        if let used, let limit, limit > 0, (context > 0 || objectContext || legacyPair) {
            partial.consider(percent: used / limit * 100, score: 40 + context)
        }
        for (rawKey, child) in object {
            walk(child, parent: rawKey, now: now, into: &partial)
        }
    }

    private static func contextScore(_ parent: String?) -> Int {
        guard let parent else { return 0 }
        let key = normalize(parent)
        var score = 0
        if key.contains("grok") { score += 30 }
        // Plan and included buckets are the cycle allowance. Weekly and on-demand are narrower.
        if key.contains("plan") || key.contains("included") { score += 25 }
        if indicatesUsage(key) { score += 15 }
        return score
    }

    private static func parentIndicatesUsage(_ parent: String?) -> Bool {
        guard let parent else { return false }
        return indicatesUsage(normalize(parent)) || normalize(parent).contains("grok")
    }

    private static func indicatesUsage(_ key: String) -> Bool {
        key.contains("usage") || key.contains("plan") || key.contains("included")
            || key.contains("weekly") || key.contains("billing") || key.contains("cycle")
            || key.contains("ondemand")
    }

    private static func normalize(_ key: String) -> String {
        key.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func finiteNumber(_ value: Any) -> Double? {
        let number: Double?
        if let text = value as? String {
            let cleaned = text.replacingOccurrences(of: "%", with: "")
                .replacingOccurrences(of: ",", with: "")
                .trimmingCharacters(in: .whitespaces)
            number = Double(cleaned)
        } else if let numeric = value as? NSNumber, !(value is Bool) {
            number = numeric.doubleValue
        } else {
            number = nil
        }
        guard let number, number.isFinite else { return nil }
        return number
    }

    private static func date(from value: Any) -> Date? {
        if let text = value as? String {
            if let epoch = epochDate(fromDigitString: text) {
                return epoch
            }
            return UsageDates.parseISO(text) ?? UsageDates.parseHuman(text)
        }
        guard let numeric = value as? NSNumber, !(value is Bool) else { return nil }
        return epochDate(from: numeric.doubleValue)
    }

    private static func epochDate(fromDigitString text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 10, trimmed.allSatisfy(\.isNumber), let raw = Double(trimmed) else {
            return nil
        }
        return epochDate(from: raw)
    }

    private static func epochDate(from raw: Double) -> Date? {
        guard raw.isFinite else { return nil }
        if raw > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: raw / 1000)
        }
        if raw > 1_000_000_000 {
            return Date(timeIntervalSince1970: raw)
        }
        return nil
    }
}
