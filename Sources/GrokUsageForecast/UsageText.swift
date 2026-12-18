import Foundation

enum UsageText {
    static func parse(html: String, now: Date, calendar: Calendar = .current) -> ParsedDashboard? {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let visible = dashboard(in: visibleText(trimmed), now: now, spaced: false, calendar: calendar)
        let embedded = embeddedJSON(in: trimmed, now: now)
        if let visible, let embedded {
            return embedded.merging(latest: visible)
        }
        if let visible { return visible }
        if let embedded { return embedded }
        return scriptText(in: trimmed, now: now, calendar: calendar)
    }

    private static func scriptText(in html: String, now: Date, calendar: Calendar) -> ParsedDashboard? {
        for body in captures("<script\\b[^>]*>([\\s\\S]*?)</script>", in: html) {
            let lowered = body.lowercased()
            guard lowered.contains("%") || lowered.contains("percent") else { continue }
            guard lowered.contains("usage") || lowered.contains("grok") else { continue }
            if let parsed = dashboard(in: body, now: now, spaced: true, calendar: calendar) {
                return parsed
            }
        }
        return nil
    }

    private static func dashboard(in text: String, now: Date, spaced: Bool, calendar: Calendar) -> ParsedDashboard? {
        let collapsed = joiningSplitDigits(replacing("\\s+", in: text, with: " "))
        guard let usagePercent = usagePercent(in: collapsed, spaced: spaced) else { return nil }
        if let match = ResetPhrase.match(in: collapsed, now: now, calendar: calendar) {
            return ParsedDashboard(
                usagePercent: usagePercent,
                cycleStart: match.start,
                cycleReset: match.reset,
                resetRank: match.rank
            )
        }
        let found = dates(in: collapsed).sorted()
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
        let reset = cycleReset ?? resetInDays(in: collapsed, now: now)
        return ParsedDashboard(
            usagePercent: usagePercent,
            cycleStart: cycleStart,
            cycleReset: reset,
            resetRank: rank(for: reset, now: now)
        )
    }

    private static func rank(for reset: Date?, now: Date) -> ResetRank {
        guard let reset else { return .none }
        let until = reset.timeIntervalSince(now)
        if until > 0, until <= CycleWindow.weeklyCutoff { return .shortWindow }
        return .monthly
    }

    private static func usagePercent(in text: String, spaced: Bool) -> Double? {
        let gap = spaced ? "\\s+\\D{0,60}?" : "\\D{0,80}"
        let leading = "(?:grok|included usage|usage|weekly limit|weekly|on-demand|plan)\(gap)(\\d{1,3}(?:\\.\\d+)?)\\s*(?:%|percent\\b)"
        if let number = firstNumber(leading, in: text) {
            return number
        }
        let trailing = "(\\d{1,3}(?:\\.\\d+)?)\\s*(?:%|percent\\b)\(spaced ? "\\s+" : "")\\D{0,48}(?:used|usage|grok|included|weekly|plan|limit)"
        if let number = firstNumber(trailing, in: text) {
            return number
        }
        if let ratio = ratioPercent(in: text) {
            return ratio
        }
        return splitPercent(in: text)
    }

    private static func ratioPercent(in text: String) -> Double? {
        let pattern = "(?:usage|included|plan|weekly|grok)\\D{0,48}(\\d{1,3}(?:,\\d{3})*)\\s+(?:of|/)\\s+(\\d{1,3}(?:,\\d{3})*)"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let used = number(at: 1, match: match, text: text),
              let limit = number(at: 2, match: match, text: text),
              limit > 0 else {
            return nil
        }
        return used / limit * 100
    }

    private static func joiningSplitDigits(_ text: String) -> String {
        replacing("(\\d)\\s+(?=\\d(?:\\s+\\d)?\\s*(?:%|percent\\b))", in: text, with: "$1")
    }

    private static func splitPercent(in text: String) -> Double? {
        let lowered = text.lowercased()
        guard lowered.contains("usage") || lowered.contains("grok") else { return nil }
        guard let raw = firstCapture("(?<!\\d)(\\d(?:\\s+\\d){1,2})\\s*(?:%|percent\\b)", in: text) else {
            return nil
        }
        let joined = raw.filter(\.isNumber)
        guard let number = Double(joined), number.isFinite, (0...1000).contains(number) else { return nil }
        return number
    }

    private static func resetInDays(in text: String, now: Date) -> Date? {
        guard let raw = firstCapture("reset\\D{0,24}(\\d{1,3})\\s+day", in: text),
              let count = Double(raw) else {
            return nil
        }
        return now.addingTimeInterval(count * 86_400)
    }

    private static func embeddedJSON(in html: String, now: Date) -> ParsedDashboard? {
        let patterns = [
            "<script\\b[^>]*id=[\"']__NEXT_DATA__[\"'][^>]*>([\\s\\S]*?)</script>",
            "<script\\b[^>]*type=[\"']application/json[\"'][^>]*>([\\s\\S]*?)</script>"
        ]
        for pattern in patterns {
            for blob in captures(pattern, in: html) {
                if let parsed = UsageParser.parseJSON(Data(blob.utf8), now: now) {
                    return parsed
                }
            }
        }
        return nil
    }

    private static func visibleText(_ html: String) -> String {
        var text = replacing("<script\\b[\\s\\S]*?</script>", in: html, with: " ")
        text = replacing("<style\\b[\\s\\S]*?</style>", in: text, with: " ")
        return strippingTags(text)
    }

    private static func strippingTags(_ html: String) -> String {
        replacing("<[^>]+>", in: html, with: " ")
    }

    private static func dates(in text: String) -> [Date] {
        var found: [Date] = []
        let iso = "\\d{4}-\\d{2}-\\d{2}(?:[T ]\\d{2}:\\d{2}(?::\\d{2})?(?:Z|[+-]\\d{2}:?\\d{2})?)?"
        found.append(contentsOf: captures(iso, in: text).compactMap(UsageDates.parseISO))
        let month = "[A-Za-z]{3,9}\\s+\\d{1,2},\\s+\\d{4}"
        found.append(contentsOf: captures(month, in: text).compactMap(UsageDates.parseHuman))
        return found
    }

    private static func firstNumber(_ pattern: String, in text: String) -> Double? {
        guard let raw = firstCapture(pattern, in: text), let number = Double(raw), number.isFinite else {
            return nil
        }
        return number
    }

    private static func number(at index: Int, match: NSTextCheckingResult, text: String) -> Double? {
        guard let range = Range(match.range(at: index), in: text) else { return nil }
        return Double(text[range].replacingOccurrences(of: ",", with: ""))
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
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}

enum UsageDates {
    static func parseISO(_ text: String) -> Date? {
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

    static func parseHuman(_ text: String) -> Date? {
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
}
