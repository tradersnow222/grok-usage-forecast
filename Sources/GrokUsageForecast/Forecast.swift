import Foundation

public enum ForecastConfidence: String, Codable, Equatable, Sendable {
    case low
    case medium
    case high
}

public struct Forecast: Equatable, Sendable {
    public let usagePercent: Double
    public let percentLeft: Double
    public let safeDailyPacePercent: Double
    public let dailyBurnPercent: Double
    public let burnReady: Bool
    public let band: PaceBand
    public let basis: VelocityBasis
    public let projectedPercentAtReset: Double
    public let confidence: ForecastConfidence
    public let lowerBoundPercent: Double
    public let upperBoundPercent: Double
    public let runOutAt: Date?
    public let menuLabel: String
    public let compactLabel: String
    public let heroTitle: String
    public let projectedFinishText: String
    public let resetCountdownText: String

    public init(
        usagePercent: Double,
        percentLeft: Double,
        safeDailyPacePercent: Double,
        dailyBurnPercent: Double,
        burnReady: Bool,
        band: PaceBand,
        basis: VelocityBasis,
        projectedPercentAtReset: Double,
        confidence: ForecastConfidence,
        lowerBoundPercent: Double,
        upperBoundPercent: Double,
        runOutAt: Date?,
        menuLabel: String,
        compactLabel: String,
        heroTitle: String,
        projectedFinishText: String,
        resetCountdownText: String
    ) {
        self.usagePercent = usagePercent
        self.percentLeft = percentLeft
        self.safeDailyPacePercent = safeDailyPacePercent
        self.dailyBurnPercent = dailyBurnPercent
        self.burnReady = burnReady
        self.band = band
        self.basis = basis
        self.projectedPercentAtReset = projectedPercentAtReset
        self.confidence = confidence
        self.lowerBoundPercent = lowerBoundPercent
        self.upperBoundPercent = upperBoundPercent
        self.runOutAt = runOutAt
        self.menuLabel = menuLabel
        self.compactLabel = compactLabel
        self.heroTitle = heroTitle
        self.projectedFinishText = projectedFinishText
        self.resetCountdownText = resetCountdownText
    }
}
