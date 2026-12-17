import Foundation

public enum PaceBand: Equatable, Sendable {
    /// Projected percent at reset is under 85.
    case onTrack
    /// Projected percent at reset is at least 85 and under 100.
    case tightPace
    /// Projected percent at reset is at least 100.
    case likelyToRunOut
}

public enum VelocityBasis: Equatable, Sendable {
    case cycleAverage
    case rollingWindow
}
