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

    public static func parseHTML(_ html: String, now: Date) -> ParsedDashboard? {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let text = visibleText(html)
        guard let usagePercent = usagePercent(in: text) else { return nil }
        let found = dates(in: text).sorted()
        let cycleStart: Date?
        let cycleReset: Date?
        if found.count >= 2 {
            cycleStart = found[0]
            cycleReset = found[found.count - 1]
        } else if let only = found.first {
            cycleStart = only < now ? only : nil
            cycleReset = only >= now ? only : nil
        } else {
            cycleStart = nil
            cycleReset = nil
        }
        return ParsedDashboard(usagePercent: usagePercent, cycleStart: cycleStart, cycleReset: cycleReset)
    }

    private struct PartialDashboard {
        var usagePercent: Double?
        var fallbackPercent: Double?
        var cycleStart: Date?
        var cycleReset: Date?

        func makeDashboard() -> ParsedDashboard? {
            guard let percent = usagePercent ?? fallbackPercent, percent.isFinite else { return nil }
            return ParsedDashboard(usagePercent: percent, cycleStart: cycleStart, cycleReset: cycleReset)
        }
    }

    private static let percentKeys: Set<String> = [
        "usagepercent", "percentused", "usagepercentage", "percentageused"
    ]
    private static let cycleStartKeys: Set<String> = [
        "billingcyclestart", "cyclestart", "periodstart", "startofmonth"
    ]
    private static let cycleResetKeys: Set<String> = [
        "billingcycleend", "cycleend", "cyclereset", "periodend", "resetat"
    ]
    private static let usedKeys: Set<String> = ["used", "numrequests", "totalused"]
    private static let limitKeys: Set<String> = ["limit", "maxrequestusage", "maxusage"]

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
        for (rawKey, child) in object {
            let key = normalize(rawKey)
            if percentKeys.contains(key), let number = finiteNumber(child) {
                partial.usagePercent = number
            } else if (key == "percent" || key == "percentage"), parentIndicatesUsage(parent), let number = finiteNumber(child) {
                partial.usagePercent = number
            } else if cycleStartKeys.contains(key), let date = date(from: child) {
                partial.cycleStart = date
            } else if cycleResetKeys.contains(key), let date = date(from: child) {
                partial.cycleReset = date
            } else if key == "start", parentIndicatesCycle(parent), let date = date(from: child) {
                partial.cycleStart = date
            } else if (key == "end" || key == "reset"), parentIndicatesCycle(parent), let date = date(from: child) {
                partial.cycleReset = date
            } else if key == "resetsinseconds" || key == "secondsuntilreset", let seconds = finiteNumber(child) {
                partial.cycleReset = now.addingTimeInterval(seconds)
            } else if usedKeys.contains(key) {
                used = finiteNumber(child)
            } else if limitKeys.contains(key) {
                limit = finiteNumber(child)
            }
        }
        if partial.fallbackPercent == nil, let used, let limit, limit > 0 {
            partial.fallbackPercent = used / limit * 100
        }
        for (rawKey, child) in object {
            walk(child, parent: rawKey, now: now, into: &partial)
        }
    }

    private static func parentIndicatesUsage(_ parent: String?) -> Bool {
        guard let parent else { return false }
        return normalize(parent).contains("usage")
    }

    private static func parentIndicatesCycle(_ parent: String?) -> Bool {
        guard let parent else { return false }
        let key = normalize(parent)
        return key.contains("cycle") || key.contains("billing") || key.contains("period")
    }

    private static func normalize(_ key: String) -> String {
        key.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func finiteNumber(_ value: Any) -> Double? {
        let number: Double?
        if let text = value as? String {
            let cleaned = text.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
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
            return parseISO(text) ?? parseHuman(text)
        }
        guard let numeric = value as? NSNumber, !(value is Bool) else { return nil }
        let raw = numeric.doubleValue
        if raw > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: raw / 1000)
        }
        if raw > 1_000_000_000 {
            return Date(timeIntervalSince1970: raw)
        }
        return nil
    }

    private static func usagePercent(in text: String) -> Double? {
        if let captured = firstCapture("usage\\D{0,48}(\\d{1,3}(?:\\.\\d+)?)\\s*%", in: text),
           let number = Double(captured), number.isFinite {
            return number
        }
        guard let captured = firstCapture("(?<!\\d)(\\d{1,3}(?:\\.\\d+)?)\\s*%", in: text),
              let number = Double(captured), number.isFinite else {
            return nil
        }
        return number
    }

    private static func visibleText(_ html: String) -> String {
        var text = html
        text = replacing("<script\\b.*?</script>", in: text, with: " ")
        text = replacing("<style\\b.*?</style>", in: text, with: " ")
        text = replacing("<[^>]+>", in: text, with: " ")
        return text
    }

    private static func dates(in text: String) -> [Date] {
        var found: [Date] = []
        let isoPattern = "\\d{4}-\\d{2}-\\d{2}(?:[T ]\\d{2}:\\d{2}(?::\\d{2})?(?:Z|[+-]\\d{2}:?\\d{2})?)?"
        found.append(contentsOf: captures(isoPattern, in: text).compactMap(parseISO))
        let monthPattern = "[A-Za-z]{3,9}\\s+\\d{1,2},\\s+\\d{4}"
        found.append(contentsOf: captures(monthPattern, in: text).compactMap(parseHuman))
        return found
    }

    private static func parseISO(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        let options: [ISO8601DateFormatter.Options] = [
            [.withInternetDateTime, .withFractionalSeconds],
            [.withInternetDateTime],
            [.withFullDate]
        ]
        for option in options {
            formatter.formatOptions = option
            if let date = formatter.date(from: text) {
                return date
            }
        }
        return nil
    }

    private static func parseHuman(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["MMM d, yyyy", "MMMM d, yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) {
                return date
            }
        }
        return nil
    }

    private static func firstCapture(_ pattern: String, in text: String) -> String? {
        captures(pattern, in: text).first
    }

    private static func captures(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            let index = match.numberOfRanges > 1 ? 1 : 0
            guard let captured = Range(match.range(at: index), in: text) else { return nil }
            return String(text[captured])
        }
    }

    private static func replacing(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
