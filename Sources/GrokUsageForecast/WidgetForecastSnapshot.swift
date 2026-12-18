import Foundation

/// Snapshot the menu-bar app writes for the widget extension.
/// JSON dates are ISO-8601. File name is `usage-forecast-snapshot.json`.
public struct WidgetForecastSnapshot: Codable, Equatable, Sendable {
    public var state: String
    public var percentLeft: Double?
    public var safeDailyPacePercent: Double?
    public var projectedEndPercent: Double?
    public var confidence: String?
    public var lowerBoundPercent: Double?
    public var upperBoundPercent: Double?
    public var runOutText: String?
    public var resetText: String?
    public var cycleKnown: Bool
    public var paceBand: String?
    public var sparkline: [Double]
    public var updatedAt: Date?

    public init(
        state: String,
        percentLeft: Double?,
        safeDailyPacePercent: Double?,
        projectedEndPercent: Double?,
        confidence: String?,
        lowerBoundPercent: Double?,
        upperBoundPercent: Double?,
        runOutText: String?,
        resetText: String?,
        cycleKnown: Bool,
        paceBand: String?,
        sparkline: [Double],
        updatedAt: Date?
    ) {
        self.state = state
        self.percentLeft = percentLeft
        self.safeDailyPacePercent = safeDailyPacePercent
        self.projectedEndPercent = projectedEndPercent
        self.confidence = confidence
        self.lowerBoundPercent = lowerBoundPercent
        self.upperBoundPercent = upperBoundPercent
        self.runOutText = runOutText
        self.resetText = resetText
        self.cycleKnown = cycleKnown
        self.paceBand = paceBand
        self.sparkline = sparkline
        self.updatedAt = updatedAt
    }

    /// One builder the host calls whenever a forecast is produced.
    /// Pass engine `percentLeft`, `safeDailyPacePercent`, `confidence`, and bounds when they exist.
    /// Until then, `percentLeft` is `100 - percentUsed`, clamped to 0...100.
    public static func make(
        isSignedIn: Bool,
        percentUsed: Double?,
        percentLeft: Double? = nil,
        safeDailyPacePercent: Double? = nil,
        projectedEndPercent: Double? = nil,
        confidence: String? = nil,
        lowerBoundPercent: Double? = nil,
        upperBoundPercent: Double? = nil,
        runOutText: String? = nil,
        resetText: String? = nil,
        cycleKnown: Bool,
        paceBand: String? = nil,
        sparkline: [Double] = [],
        updatedAt: Date? = nil
    ) -> WidgetForecastSnapshot {
        if !isSignedIn {
            return WidgetForecastSnapshot(
                state: "signedOut",
                percentLeft: nil,
                safeDailyPacePercent: nil,
                projectedEndPercent: nil,
                confidence: nil,
                lowerBoundPercent: nil,
                upperBoundPercent: nil,
                runOutText: nil,
                resetText: nil,
                cycleKnown: false,
                paceBand: nil,
                sparkline: [],
                updatedAt: nil
            )
        }
        let left = percentLeft ?? percentUsed.map(Self.percentLeft(fromUsed:))
        let ready = left != nil || percentUsed != nil
        return WidgetForecastSnapshot(
            state: ready ? "ready" : "syncing",
            percentLeft: left,
            safeDailyPacePercent: safeDailyPacePercent,
            projectedEndPercent: projectedEndPercent,
            confidence: confidence,
            lowerBoundPercent: lowerBoundPercent,
            upperBoundPercent: upperBoundPercent,
            runOutText: runOutText,
            resetText: cycleKnown ? resetText : nil,
            cycleKnown: cycleKnown,
            paceBand: paceBand,
            sparkline: sparkline,
            updatedAt: updatedAt
        )
    }

    public static func percentLeft(fromUsed percentUsed: Double) -> Double {
        guard percentUsed.isFinite else { return 0 }
        return min(100, max(0, 100 - percentUsed))
    }

    /// Maps the current pace enum onto the snapshot contract until the engine emits these tokens.
    public static func paceBandToken(_ band: PaceBand) -> String {
        switch band {
        case .onTrack:
            return "safe"
        case .tightPace:
            return "watch"
        case .likelyToRunOut:
            return "hot"
        }
    }
}

public enum WidgetSnapshotFile {
    public static let fileName = "usage-forecast-snapshot.json"
    public static let appGroupInfoKey = "AppGroupIdentifier"

    /// Prefers Info.plist `AppGroupIdentifier` (`APP_GROUP_ID` from Bundle.xcconfig).
    /// Last resort, when that key is missing or still an unresolved build setting,
    /// is `group.` plus the bundle id. xcconfig sets
    /// `APP_GROUP_ID = group.$(BUNDLE_ID_PREFIX).grok-usage-forecast` and the bundle id
    /// is `$(BUNDLE_ID_PREFIX).grok-usage-forecast`, so the two strings match.
    public static func appGroupIdentifier(
        infoDictionary: [String: Any],
        bundleIdentifier: String?
    ) -> String? {
        if let raw = infoDictionary[appGroupInfoKey] as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !trimmed.contains("$(") {
                return trimmed
            }
        }
        return lastResortAppGroupIdentifier(bundleIdentifier: bundleIdentifier)
    }

    public static func lastResortAppGroupIdentifier(bundleIdentifier: String?) -> String? {
        guard let bundleIdentifier else { return nil }
        let trimmed = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return "group.\(trimmed)"
    }

    /// App Group container when the system returns one. Otherwise Application Support.
    public static func directoryURL(
        groupIdentifier: String?,
        containerURL: (String) -> URL?,
        applicationSupportURL: URL
    ) -> URL {
        if let groupIdentifier, let container = containerURL(groupIdentifier) {
            return container
        }
        return applicationSupportURL
    }

    @discardableResult
    public static func write(
        _ snapshot: WidgetForecastSnapshot,
        to directory: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(fileName)
        try encoder().encode(snapshot).write(to: url, options: .atomic)
        return url
    }

    public static func read(from directory: URL) throws -> WidgetForecastSnapshot? {
        let url = directory.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try decoder().decode(WidgetForecastSnapshot.self, from: Data(contentsOf: url))
    }

    /// Host entry point. Unsigned builds get a nil container and land in Application Support.
    @discardableResult
    public static func writeFromHost(
        _ snapshot: WidgetForecastSnapshot,
        applicationSupportURL: URL,
        fileManager: FileManager = .default,
        infoDictionary: [String: Any]? = nil,
        bundleIdentifier: String? = nil
    ) throws -> URL {
        let info = infoDictionary ?? Bundle.main.infoDictionary ?? [:]
        let bundleID = bundleIdentifier ?? Bundle.main.bundleIdentifier
        let group = appGroupIdentifier(infoDictionary: info, bundleIdentifier: bundleID)
        let directory = directoryURL(
            groupIdentifier: group,
            containerURL: { hostContainerURL(fileManager: fileManager, identifier: $0) },
            applicationSupportURL: applicationSupportURL
        )
        return try write(snapshot, to: directory, fileManager: fileManager)
    }

    private static func hostContainerURL(fileManager: FileManager, identifier: String) -> URL? {
        #if canImport(Darwin)
        return fileManager.containerURL(forSecurityApplicationGroupIdentifier: identifier)
        #else
        _ = (fileManager, identifier)
        return nil
        #endif
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
