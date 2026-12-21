import Foundation

public struct SnapshotStore: Sendable {
    /// Folder the app passes: ~/Library/Application Support/grok-usage-forecast/
    public static let applicationSupportDirectoryName = "grok-usage-forecast"

    public let directoryURL: URL

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    public func loadSnapshots() throws -> [UsageSnapshot] {
        guard let data = try read(file: "snapshots.json") else { return [] }
        return try Self.decoder().decode([UsageSnapshot].self, from: data)
    }

    public func saveSnapshots(_ snapshots: [UsageSnapshot]) throws {
        try write(try Self.encoder().encode(snapshots), file: "snapshots.json")
    }

    public func loadCycleWindow() throws -> CycleWindow? {
        guard let data = try read(file: "cycle-window.json") else { return nil }
        if data == Data("null".utf8) { return nil }
        return try Self.decoder().decode(CycleWindow.self, from: data)
    }

    public func saveCycleWindow(_ cycle: CycleWindow?) throws {
        if let cycle {
            try write(try Self.encoder().encode(cycle), file: "cycle-window.json")
        } else {
            try write(Data("null".utf8), file: "cycle-window.json")
        }
    }

    public func loadCycleArchives() throws -> [CycleArchive] {
        guard let data = try read(file: "cycle-archives.json") else { return [] }
        return try Self.decoder().decode([CycleArchive].self, from: data)
    }

    public func saveCycleArchives(_ archives: [CycleArchive]) throws {
        try write(try Self.encoder().encode(archives), file: "cycle-archives.json")
    }

    public func loadRefreshInterval() throws -> RefreshInterval {
        let state = try loadState()
        return RefreshInterval.automaticCadence(storedRawValue: state.refreshInterval)
    }

    public func saveRefreshInterval(_ interval: RefreshInterval) throws {
        var state = try loadState()
        state.refreshInterval = interval.rawValue
        try saveState(state)
    }

    public func loadLastETag() throws -> String? {
        try loadState().lastETag
    }

    public func saveLastETag(_ etag: String?) throws {
        var state = try loadState()
        state.lastETag = etag
        try saveState(state)
    }

    public func loadLastSuccessDate() throws -> Date? {
        try loadState().lastSuccess
    }

    public func saveLastSuccessDate(_ date: Date?) throws {
        var state = try loadState()
        state.lastSuccess = date
        try saveState(state)
    }

    public func exportJSON() throws -> Data {
        let payload = ExportPayload(
            snapshots: try loadSnapshots(),
            cycle: try loadCycleWindow(),
            archives: try loadCycleArchives(),
            refreshInterval: try loadRefreshInterval().rawValue,
            lastETag: try loadLastETag(),
            lastSuccess: try loadLastSuccessDate()
        )
        return try Self.encoder().encode(payload)
    }

    private struct StoredState: Codable {
        var refreshInterval: Int
        var lastETag: String?
        var lastSuccess: Date?
    }

    private struct ExportPayload: Codable {
        var snapshots: [UsageSnapshot]
        var cycle: CycleWindow?
        var archives: [CycleArchive]
        var refreshInterval: Int
        var lastETag: String?
        var lastSuccess: Date?
    }

    private func loadState() throws -> StoredState {
        guard let data = try read(file: "state.json") else {
            return StoredState(refreshInterval: RefreshInterval.default.rawValue, lastETag: nil, lastSuccess: nil)
        }
        return try Self.decoder().decode(StoredState.self, from: data)
    }

    private func saveState(_ state: StoredState) throws {
        try write(try Self.encoder().encode(state), file: "state.json")
    }

    private func read(file name: String) throws -> Data? {
        let url = directoryURL.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    private func write(_ data: Data, file name: String) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let url = directoryURL.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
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
