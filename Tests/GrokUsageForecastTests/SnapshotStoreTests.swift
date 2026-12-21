import XCTest
import GrokUsageForecast

final class SnapshotStoreTests: XCTestCase {
    func testSavesJSONAndExports() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("grok-usage-forecast-\(UUID().uuidString)", isDirectory: true)
        let store = SnapshotStore(directoryURL: directory)
        let recorded = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshots = [UsageSnapshot(recordedAt: recorded, usagePercent: 41)]
        let cycle = CycleWindow(start: recorded.addingTimeInterval(-3600), reset: recorded.addingTimeInterval(3600))
        try store.saveSnapshots(snapshots)
        try store.saveCycleWindow(cycle)
        try store.saveRefreshInterval(.thirtySeconds)
        try store.saveLastETag("etag-1")
        try store.saveLastSuccessDate(recorded)

        XCTAssertEqual(try store.loadSnapshots(), snapshots)
        XCTAssertEqual(try store.loadCycleWindow(), cycle)
        XCTAssertEqual(try store.loadRefreshInterval(), .thirtySeconds)
        XCTAssertEqual(try store.loadLastETag(), "etag-1")
        XCTAssertEqual(try store.loadLastSuccessDate(), recorded)

        let exported = try JSONSerialization.jsonObject(with: try store.exportJSON()) as? [String: Any]
        XCTAssertEqual(exported?["refreshInterval"] as? Int, 30)
        XCTAssertEqual(exported?["lastETag"] as? String, "etag-1")
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(names.sorted(), ["cycle-window.json", "snapshots.json", "state.json"])
    }

    func testLegacyStoredRefreshIntervalLoadsAutomaticCadence() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("grok-usage-forecast-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = SnapshotStore(directoryURL: directory)
        let legacy = Data("{\"refreshInterval\":900}".utf8)
        try legacy.write(to: directory.appendingPathComponent("state.json"), options: .atomic)
        XCTAssertEqual(try store.loadRefreshInterval(), .thirtySeconds)
        XCTAssertEqual(try store.loadRefreshInterval().seconds, 30)
    }
}
