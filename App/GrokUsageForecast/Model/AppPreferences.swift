import Foundation

// User rule: UserDefaults for lightweight settings. Snapshots stay in SnapshotStore.
struct AppPreferences {
    private let defaults: UserDefaults

    private enum Key {
        static let interval = "grok-usage-forecast.interval-seconds"
        static let compact = "grok-usage-forecast.compact-label"
        static let signedIn = "grok-usage-forecast.signed-in"
        static let cycleStart = "grok-usage-forecast.cycle-start"
        static let cycleReset = "grok-usage-forecast.cycle-reset"
        static let lastBand = "grok-usage-forecast.last-band"
        static let eTag = "grok-usage-forecast.etag"
        static let lastModified = "grok-usage-forecast.last-modified"
        static let widget = "grok-usage-forecast.desktop-widget"
        static let widgetX = "grok-usage-forecast.widget-x"
        static let widgetY = "grok-usage-forecast.widget-y"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var intervalRaw: Int {
        get {
            let stored = defaults.integer(forKey: Key.interval)
            return [60, 120, 300, 900].contains(stored) ? stored : 300
        }
        set { defaults.set(newValue, forKey: Key.interval) }
    }

    var prefersCompact: Bool {
        get { defaults.bool(forKey: Key.compact) }
        set { defaults.set(newValue, forKey: Key.compact) }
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

    var showsDesktopWidget: Bool {
        get {
            guard defaults.object(forKey: Key.widget) != nil else { return true }
            return defaults.bool(forKey: Key.widget)
        }
        set { defaults.set(newValue, forKey: Key.widget) }
    }

    var widgetOriginX: Double? {
        get { optionalDouble(forKey: Key.widgetX) }
        set { setOptional(newValue, forKey: Key.widgetX) }
    }

    var widgetOriginY: Double? {
        get { optionalDouble(forKey: Key.widgetY) }
        set { setOptional(newValue, forKey: Key.widgetY) }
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

    private func optionalDouble(forKey key: String) -> Double? {
        guard defaults.object(forKey: key) != nil else { return nil }
        return defaults.double(forKey: key)
    }

    private func setOptional(_ value: Double?, forKey key: String) {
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
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("grok-usage-forecast", isDirectory: true)
    }
}
