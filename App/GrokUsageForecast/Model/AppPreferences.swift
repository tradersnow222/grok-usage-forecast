import Foundation
import GrokUsageForecast

// User rule: UserDefaults for lightweight settings. Snapshots stay in SnapshotStore.
struct AppPreferences {
    private let defaults: UserDefaults

    private enum Key {
        static let interval = "grok-usage-forecast.interval-seconds"
        static let compact = "grok-usage-forecast.compact-label"
        static let burnRate = "grok-usage-forecast.burn-rate-mode"
        static let signedIn = "grok-usage-forecast.signed-in"
        static let cycleStart = "grok-usage-forecast.cycle-start"
        static let cycleReset = "grok-usage-forecast.cycle-reset"
        static let cycleVerified = "grok-usage-forecast.cycle-verified"
        static let lastBand = "grok-usage-forecast.last-band"
        static let eTag = "grok-usage-forecast.etag"
        static let lastModified = "grok-usage-forecast.last-modified"
        static let resolvedDashboard = "grok-usage-forecast.resolved-dashboard"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var intervalRaw: Int {
        get {
            let stored = defaults.integer(forKey: Key.interval)
            return RefreshInterval(rawValue: stored)?.rawValue ?? RefreshInterval.default.rawValue
        }
        set { defaults.set(newValue, forKey: Key.interval) }
    }

    var prefersCompact: Bool {
        get { defaults.bool(forKey: Key.compact) }
        set { defaults.set(newValue, forKey: Key.compact) }
    }

    var burnRateMode: BurnRateDisplayMode {
        get {
            let stored = defaults.string(forKey: Key.burnRate) ?? ""
            return BurnRateDisplayMode(rawValue: stored) ?? .perDay
        }
        set { defaults.set(newValue.rawValue, forKey: Key.burnRate) }
    }

    var isSignedIn: Bool {
        get { defaults.bool(forKey: Key.signedIn) }
        set { defaults.set(newValue, forKey: Key.signedIn) }
    }

    var cycleStart: Date? {
        get { date(forKey: Key.cycleStart) }
        set { set(newValue, forKey: Key.cycleStart) }
    }

    var cycleReset: Date? {
        get { date(forKey: Key.cycleReset) }
        set { set(newValue, forKey: Key.cycleReset) }
    }

    /// True only after this version saved a cycle resolved from live billing dates.
    /// Missing on upgraded v1.0.0 installs, so it reads false and the saved cycle is dropped.
    var cycleVerified: Bool {
        get { defaults.bool(forKey: Key.cycleVerified) }
        set { defaults.set(newValue, forKey: Key.cycleVerified) }
    }

    var lastBand: String? {
        get {
            let value = defaults.string(forKey: Key.lastBand)
            return value?.isEmpty == false ? value : nil
        }
        set { store(newValue, forKey: Key.lastBand) }
    }

    var eTag: String? {
        get { defaults.string(forKey: Key.eTag) }
        set { store(newValue, forKey: Key.eTag) }
    }

    var lastModified: String? {
        get { defaults.string(forKey: Key.lastModified) }
        set { store(newValue, forKey: Key.lastModified) }
    }

    /// Last dashboard page that finished loading. Nil after sign-out, so the next load uses the cursor.com entry URL.
    var resolvedDashboardURL: URL? {
        get {
            guard let raw = defaults.string(forKey: Key.resolvedDashboard), !raw.isEmpty else { return nil }
            return URL(string: raw)
        }
        set { store(newValue?.absoluteString, forKey: Key.resolvedDashboard) }
    }

    private func date(forKey key: String) -> Date? {
        let stored = defaults.double(forKey: key)
        guard stored > 0 else { return nil }
        return Date(timeIntervalSince1970: stored)
    }

    private func store(_ value: String?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private func set(_ date: Date?, forKey key: String) {
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

enum SupportDirectory {
    static var url: URL {
        WidgetSnapshotStore.applicationSupportDirectory()
    }
}
