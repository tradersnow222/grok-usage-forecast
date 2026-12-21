import GrokUsageForecast
import SwiftUI

// User rule: axis labels stay in their own file under 300 lines.
struct SparklineAxisLabels: View {
    let cycleStart: Date?
    let cycleReset: Date?
    let liveDate: Date?
    let runOutAt: Date?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                if let cycleStart {
                    Text(SparklineChartLayout.startAxisLabel(cycleStart))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                todayLabel(width: width)
                if let runOutAt, let cycleStart, let cycleReset, cycleReset > cycleStart {
                    runOutWeekday(runOutAt, start: cycleStart, reset: cycleReset, width: width)
                }
                if let cycleReset {
                    Text(SparklineChartLayout.resetAxisLabel(cycleReset))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .frame(height: 16)
        .padding(.leading, 28)
    }

    @ViewBuilder
    private func todayLabel(width: CGFloat) -> some View {
        let todayT = todayFraction
        let label = SparklineChartLayout.todayAxisLabel(todayT: todayT, plotWidth: Double(width))
        if !label.isHidden {
            Text(SparklineChartLayout.todayLabel)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.primary)
                .position(x: CGFloat(label.x), y: 8)
        }
    }

    @ViewBuilder
    private func runOutWeekday(_ runOut: Date, start: Date, reset: Date, width: CGFloat) -> some View {
        let runOutT = SparklineChartLayout.cycleFraction(date: runOut, start: start, reset: reset)
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: SparklineChartLayout.runOutWeekday(runOut),
            runOutT: runOutT,
            todayT: todayFraction,
            plotWidth: Double(max(width, 1))
        )
        if !label.isHidden {
            Text(label.weekday)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.38))
                .position(
                    x: CGFloat(SparklineChartLayout.axisX(t: label.t, plotWidth: Double(width))) + CGFloat(label.xShift),
                    y: 8
                )
        }
    }

    private var todayFraction: Double {
        guard let liveDate, let cycleStart, let cycleReset, cycleReset > cycleStart else {
            return 0.5
        }
        return SparklineChartLayout.cycleFraction(date: liveDate, start: cycleStart, reset: cycleReset)
    }
}
