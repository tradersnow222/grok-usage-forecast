import Foundation

/// Ranks a JSON reset field. Weekly usage dates beat an 8-day window, which beats a monthly billing end.
enum ResetKeyRank {
    private static let cycleStartKeys: Set<String> = [
        "billingcyclestart", "cyclestart", "periodstart", "startofmonth",
        "billingperiodstart", "weekstart"
    ]

    /// `nil` when the key is not a cycle start. `true` when that start belongs to the weekly window.
    static func startIsWeekly(key: String, parent: String?) -> Bool? {
        if key == "weekstart" || (key == "start" && parentIsWeeklyUsageOrQuota(parent)) {
            return true
        }
        if cycleStartKeys.contains(key) {
            return false
        }
        if key == "start", parentIndicatesCycle(parent) {
            return parentIsWeeklyUsageOrQuota(parent)
        }
        return nil
    }

    static func rank(key: String, parent: String?, date: Date, now: Date) -> ResetRank? {
        if key == "weeklyresetat" || key == "usageresetat" {
            return .weekly
        }
        if isMonthlyBillingKey(key) {
            return .monthly
        }
        guard isGenericResetKey(key, parent: parent) else { return nil }
        if parentIsWeeklyUsageOrQuota(parent), isUsageResetKey(key) {
            return .weekly
        }
        if isShortWindow(date, now: now), isShortWindowKey(key) {
            return .shortWindow
        }
        return .monthly
    }

    private static func isMonthlyBillingKey(_ key: String) -> Bool {
        switch key {
        case "billingcycleend", "billingperiodend", "periodend":
            return true
        default:
            return key.contains("invoice")
        }
    }

    private static func isGenericResetKey(_ key: String, parent: String?) -> Bool {
        switch key {
        case "resetat", "resetsat", "nextreset", "resetdate", "cyclereset", "cycleend", "windowend":
            return true
        case "end", "reset":
            return parentIndicatesCycle(parent) || parentIsWeeklyUsageOrQuota(parent)
        default:
            return false
        }
    }

    private static func isUsageResetKey(_ key: String) -> Bool {
        switch key {
        case "resetat", "resetsat", "reset", "end", "resetdate", "nextreset", "windowend":
            return true
        default:
            return false
        }
    }

    private static func isShortWindowKey(_ key: String) -> Bool {
        switch key {
        case "resetat", "windowend", "resetsat", "nextreset", "resetdate", "cyclereset", "cycleend", "end", "reset":
            return true
        default:
            return false
        }
    }

    private static func isShortWindow(_ date: Date, now: Date) -> Bool {
        let until = date.timeIntervalSince(now)
        return until > 0 && until <= CycleWindow.weeklyCutoff
    }

    private static func parentIsWeeklyUsageOrQuota(_ parent: String?) -> Bool {
        guard let parent else { return false }
        let key = normalize(parent)
        return key.contains("weekly") || key.contains("usage") || key.contains("quota")
    }

    private static func parentIndicatesCycle(_ parent: String?) -> Bool {
        guard let parent else { return false }
        let key = normalize(parent)
        return key.contains("cycle") || key.contains("billing") || key.contains("period") || key.contains("weekly")
    }

    private static func normalize(_ key: String) -> String {
        key.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
