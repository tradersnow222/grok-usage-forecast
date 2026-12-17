// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "grok-usage-forecast",
    products: [
        .library(name: "GrokUsageForecast", targets: ["GrokUsageForecast"])
    ],
    targets: [
        .target(name: "GrokUsageForecast"),
        .testTarget(
            name: "GrokUsageForecastTests",
            dependencies: ["GrokUsageForecast"]
        )
    ]
)
