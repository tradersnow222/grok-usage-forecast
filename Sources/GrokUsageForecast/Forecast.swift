import Foundation

public struct Forecast: Equatable, Sendable {
    public let usagePercent: Double
    public let band: PaceBand
    public let basis: VelocityBasis
    public let projectedPercentAtReset: Double
    public let runOutAt: Date?
    public let menuLabel: String
    public let compactLabel: String
    public let heroTitle: String
    public let projectedFinishText: String
    public let resetCountdownText: String

    public init(
        usagePercent: Double,
        band: PaceBand,
        basis: VelocityBasis,
        projectedPercentAtReset: Double,
        runOutAt: Date?,
        menuLabel: String,
        compactLabel: String,
        heroTitle: String,
        projectedFinishText: String,
        resetCountdownText: String
    ) {
        self.usagePercent = usagePercent
        self.band = band
        self.basis = basis
        self.projectedPercentAtReset = projectedPercentAtReset
        self.runOutAt = runOutAt
        self.menuLabel = menuLabel
        self.compactLabel = compactLabel
        self.heroTitle = heroTitle
        self.projectedFinishText = projectedFinishText
        self.resetCountdownText = resetCountdownText
    }
}
