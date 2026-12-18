import Foundation

/// Shared widget file. The host writes it and the widget reads it.
/// Dates are ISO-8601. File name is `usage-forecast-snapshot.json`.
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
    public var percentUsed: Double?
    public var dailyBurnPercent: Double?
    public var burnReady: Bool
    public var burnRateMode: String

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
        updatedAt: Date?,
        percentUsed: Double? = nil,
        dailyBurnPercent: Double? = nil,
        burnReady: Bool = false,
        burnRateMode: String = BurnRateDisplayMode.perDay.rawValue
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
        self.percentUsed = percentUsed
        self.dailyBurnPercent = dailyBurnPercent
        self.burnReady = burnReady
        self.burnRateMode = burnRateMode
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
        updatedAt: nil,
        percentUsed: 14,
        dailyBurnPercent: 4.2,
        burnReady: true,
        burnRateMode: BurnRateDisplayMode.perDay.rawValue
    )

    /// One builder the host can call. Pass engine `percentLeft` and `safeDailyPacePercent` when they exist.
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
                state: stateSignedOut,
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
        let used = ForecastDisplay.usedPercent(usagePercent: percentUsed, percentLeft: left)
        return WidgetForecastSnapshot(
            state: ready ? stateReady : stateSyncing,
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
            updatedAt: updatedAt,
            percentUsed: isSignedIn ? used : nil
        )
    }

    public static func percentLeft(fromUsed percentUsed: Double) -> Double {
        guard percentUsed.isFinite else { return 0 }
        return min(100, max(0, 100 - percentUsed))
    }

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

extension WidgetForecastSnapshot {
    private enum CodingKeys: String, CodingKey {
        case state, percentLeft, safeDailyPacePercent, projectedEndPercent, confidence
        case lowerBoundPercent, upperBoundPercent, runOutText, resetText, cycleKnown
        case paceBand, sparkline, updatedAt, percentUsed, dailyBurnPercent, burnReady, burnRateMode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = try container.decode(String.self, forKey: .state)
        percentLeft = try container.decodeIfPresent(Double.self, forKey: .percentLeft)
        safeDailyPacePercent = try container.decodeIfPresent(Double.self, forKey: .safeDailyPacePercent)
        projectedEndPercent = try container.decodeIfPresent(Double.self, forKey: .projectedEndPercent)
        confidence = try container.decodeIfPresent(String.self, forKey: .confidence)
        lowerBoundPercent = try container.decodeIfPresent(Double.self, forKey: .lowerBoundPercent)
        upperBoundPercent = try container.decodeIfPresent(Double.self, forKey: .upperBoundPercent)
        runOutText = try container.decodeIfPresent(String.self, forKey: .runOutText)
        resetText = try container.decodeIfPresent(String.self, forKey: .resetText)
        cycleKnown = try container.decodeIfPresent(Bool.self, forKey: .cycleKnown) ?? false
        paceBand = try container.decodeIfPresent(String.self, forKey: .paceBand)
        sparkline = try container.decodeIfPresent([Double].self, forKey: .sparkline) ?? []
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
        percentUsed = try container.decodeIfPresent(Double.self, forKey: .percentUsed)
        dailyBurnPercent = try container.decodeIfPresent(Double.self, forKey: .dailyBurnPercent)
        burnReady = try container.decodeIfPresent(Bool.self, forKey: .burnReady) ?? false
        burnRateMode = try container.decodeIfPresent(String.self, forKey: .burnRateMode)
            ?? BurnRateDisplayMode.perDay.rawValue
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(percentLeft, forKey: .percentLeft)
        try container.encodeIfPresent(safeDailyPacePercent, forKey: .safeDailyPacePercent)
        try container.encodeIfPresent(projectedEndPercent, forKey: .projectedEndPercent)
        try container.encodeIfPresent(confidence, forKey: .confidence)
        try container.encodeIfPresent(lowerBoundPercent, forKey: .lowerBoundPercent)
        try container.encodeIfPresent(upperBoundPercent, forKey: .upperBoundPercent)
        try container.encodeIfPresent(runOutText, forKey: .runOutText)
        try container.encodeIfPresent(resetText, forKey: .resetText)
        try container.encode(cycleKnown, forKey: .cycleKnown)
        try container.encodeIfPresent(paceBand, forKey: .paceBand)
        try container.encode(sparkline, forKey: .sparkline)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(percentUsed, forKey: .percentUsed)
        try container.encodeIfPresent(dailyBurnPercent, forKey: .dailyBurnPercent)
        try container.encode(burnReady, forKey: .burnReady)
        try container.encode(burnRateMode, forKey: .burnRateMode)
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

    /// Host entry point kept for tests. The app publishes through `WidgetSnapshotStore`.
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
