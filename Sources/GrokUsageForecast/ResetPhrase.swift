import Foundation

/// Explicit reset copy from the usage page.
/// "Resets in 6 hours", "Resets Dec 24", and "Resets Mon" are real reset dates.
/// A missing phrase stays nil. This does not invent a calendar month end.
enum ResetPhrase {
    static func date(in text: String, now: Date) -> Date? {
        if let interval = interval(in: text, now: now) { return interval }
        if let dated = monthDay(in: text, now: now) { return dated }
        return weekday(in: text, now: now)
    }

    private static func interval(in text: String, now: Date) -> Date? {
        let pattern = "resets?\\s+in\\s+(\\d+)\\s*(days?|hours?|minutes?|mins?)(?:\\s+(\\d+)\\s*(days?|hours?|minutes?|mins?))?(?:\\s+(\\d+)\\s*(days?|hours?|minutes?|mins?))?"
        guard let groups = captureGroups(pattern, in: text) else { return nil }
        var total: TimeInterval = 0
        var matched = false
        var index = 0
        while index + 1 < groups.count {
            let countText = groups[index]
            let unit = groups[index + 1]
            index += 2
            guard !countText.isEmpty, !unit.isEmpty, let count = Double(countText), let seconds = unitSeconds(unit) else {
                continue
            }
            total += count * seconds
            matched = true
        }
        guard matched, total > 0 else { return nil }
        return now.addingTimeInterval(total)
    }

    private static func monthDay(in text: String, now: Date) -> Date? {
        let months = "january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|nov|dec"
        let pattern = "resets?\\s+(?:on\\s+)?(\(months))\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:\\s*,?\\s*(\\d{4}))?"
        guard let groups = captureGroups(pattern, in: text),
              groups.count >= 2,
              let month = monthIndex(groups[0]),
              let day = Int(groups[1]) else {
            return nil
        }
        let calendar = utcCalendar()
        let year = groups.count > 2 && !groups[2].isEmpty ? Int(groups[2]) : calendar.component(.year, from: now)
        guard let year, let dated = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        if dated > now { return dated }
        return calendar.date(byAdding: .year, value: 1, to: dated)
    }

    private static func weekday(in text: String, now: Date) -> Date? {
        let names = "monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tues|tue|wed|thurs|thur|thu|fri|sat|sun"
        let pattern = "resets?\\s+(?:on\\s+)?(\(names))\\b"
        guard let groups = captureGroups(pattern, in: text),
              let token = groups.first,
              let weekday = weekdayIndex(token) else {
            return nil
        }
        let calendar = utcCalendar()
        let today = calendar.startOfDay(for: now)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            guard calendar.component(.weekday, from: day) == weekday else { continue }
            if offset == 0 {
                guard let end = calendar.date(byAdding: .day, value: 1, to: day), end > now else { continue }
                return end
            }
            return day
        }
        return nil
    }

    private static func unitSeconds(_ unit: String) -> TimeInterval? {
        switch unit.lowercased() {
        case "day", "days":
            return 86_400
        case "hour", "hours":
            return 3_600
        case "min", "mins", "minute", "minutes":
            return 60
        default:
            return nil
        }
    }

    private static func monthIndex(_ token: String) -> Int? {
        switch token.lowercased() {
        case "jan", "january": return 1
        case "feb", "february": return 2
        case "mar", "march": return 3
        case "apr", "april": return 4
        case "may": return 5
        case "jun", "june": return 6
        case "jul", "july": return 7
        case "aug", "august": return 8
        case "sep", "sept", "september": return 9
        case "oct", "october": return 10
        case "nov", "november": return 11
        case "dec", "december": return 12
        default: return nil
        }
    }

    private static func weekdayIndex(_ token: String) -> Int? {
        switch token.lowercased() {
        case "sun", "sunday": return 1
        case "mon", "monday": return 2
        case "tue", "tues", "tuesday": return 3
        case "wed", "wednesday": return 4
        case "thu", "thur", "thurs", "thursday": return 5
        case "fri", "friday": return 6
        case "sat", "saturday": return 7
        default: return nil
        }
    }

    private static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private static func captureGroups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        var groups: [String] = []
        for index in 1..<match.numberOfRanges {
            guard let captured = Range(match.range(at: index), in: text) else {
                groups.append("")
                continue
            }
            groups.append(String(text[captured]))
        }
        return groups
    }
}
