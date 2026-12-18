import Foundation

/// Shared widget file. The host writes it and the widget reads it.
/// Dates are ISO-8601.
public struct WidgetForecastSnapshot: Codable, Equatable, Sendable {
    public static let stateReady = "ready"
    public static let stateSyncing = "syncing"
    public static let stateSignedOut = "signedOut"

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

    public static let syncing = WidgetForecastSnapshot(
        state: stateSyncing,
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

    public static let placeholder = WidgetForecastSnapshot(
        state: stateReady,
        percentLeft: 86,
        safeDailyPacePercent: 14.3,
        projectedEndPercent: 62,
        confidence: "medium",
        lowerBoundPercent: 48,
        upperBoundPercent: 76,
        runOutText: nil,
        resetText: "12d before reset",
        cycleKnown: true,
        paceBand: "safe",
        sparkline: [4, 8, 11, 14],
        updatedAt: nil
    )

    public static func encode(_ snapshot: WidgetForecastSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(WidgetSnapshotDate.encode(date))
        }
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    public static func decode(_ data: Data) throws -> WidgetForecastSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = WidgetSnapshotDate.decode(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Expected an ISO-8601 date."
                )
            }
            return date
        }
        return try decoder.decode(WidgetForecastSnapshot.self, from: data)
    }
}

enum WidgetSnapshotDate {
    static func encode(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func decode(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }
}

/// Reads Info.plist key AppGroupIdentifier. The last resort matches
/// `APP_GROUP_ID = group.$(BUNDLE_ID_PREFIX).grok-usage-forecast` in App/Config/Bundle.xcconfig.
public enum AppGroupIdentifier {
    public static let infoPlistKey = "AppGroupIdentifier"

    public static func resolve(bundle: Bundle) -> String {
        let value = bundle.object(forInfoDictionaryKey: infoPlistKey) as? String
        return resolve(infoValue: value, bundleIdentifier: bundle.bundleIdentifier)
    }

    public static func resolve(infoValue: String?, bundleIdentifier: String?) -> String {
        if let value = infoValue?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty,
           !value.contains("$(") {
            return value
        }
        return fallback(bundleIdentifier: bundleIdentifier)
    }

    public static func fallback(bundleIdentifier: String?) -> String {
        let identifier = bundleIdentifier ?? ""
        let marker = ".grok-usage-forecast"
        if let range = identifier.range(of: marker), range.lowerBound > identifier.startIndex {
            let prefix = identifier[..<range.lowerBound]
            return "group.\(prefix).grok-usage-forecast"
        }
        return "group.local.grok-usage-forecast"
    }
}

public enum WidgetSnapshotStore {
    public static let fileName = "usage-forecast-snapshot.json"
    /// Same folder as SnapshotStore.applicationSupportDirectoryName.
    public static let applicationSupportFolderName = "grok-usage-forecast"

    public static func applicationSupportDirectory(fileManager: FileManager = .default) -> URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent(applicationSupportFolderName, isDirectory: true)
    }

    public static func fileURL(
        groupIdentifier: String,
        applicationSupportDirectory: URL,
        containerLookup: (String) -> URL?
    ) -> URL {
        let folder = containerLookup(groupIdentifier) ?? applicationSupportDirectory
        return folder.appendingPathComponent(fileName, isDirectory: false)
    }

    public static func defaultFileURL(
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) -> URL {
        fileURL(
            groupIdentifier: AppGroupIdentifier.resolve(bundle: bundle),
            applicationSupportDirectory: applicationSupportDirectory(fileManager: fileManager),
            containerLookup: { identifier in
                containerURL(for: identifier, fileManager: fileManager)
            }
        )
    }

    public static func write(
        _ snapshot: WidgetForecastSnapshot,
        to url: URL,
        fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try WidgetForecastSnapshot.encode(snapshot).write(to: url, options: .atomic)
    }

    public static func read(from url: URL) throws -> WidgetForecastSnapshot {
        try WidgetForecastSnapshot.decode(Data(contentsOf: url))
    }

    public static func writeDefault(
        _ snapshot: WidgetForecastSnapshot,
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) throws {
        try write(snapshot, to: defaultFileURL(bundle: bundle, fileManager: fileManager), fileManager: fileManager)
    }

    public static func readDefault(
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) -> WidgetForecastSnapshot {
        (try? read(from: defaultFileURL(bundle: bundle, fileManager: fileManager))) ?? .syncing
    }

    private static func containerURL(for groupIdentifier: String, fileManager: FileManager) -> URL? {
        #if os(macOS) || os(iOS) || os(tvOS) || os(watchOS)
        return fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
        #else
        _ = fileManager
        return nil
        #endif
    }
}
