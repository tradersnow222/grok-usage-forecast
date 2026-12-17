import Foundation

public struct CycleWindow: Codable, Equatable, Sendable {
    public let start: Date
    public let reset: Date

    public init(start: Date, reset: Date) {
        self.start = start
        self.reset = reset
    }
}
