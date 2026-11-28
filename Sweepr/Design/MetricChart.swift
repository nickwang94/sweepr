import Charts
import SwiftUI

enum ChartWindow: Int, CaseIterable, Identifiable {
    case oneMinute = 60, fiveMinutes = 300, fifteenMinutes = 900

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .oneMinute: "1 min"
        case .fiveMinutes: "5 min"
        case .fifteenMinutes: "15 min"
        }
    }
}

/// Filled area for the primary series, a lighter line for the secondary series.
/// Axis labels and ticks sit outside the clipped plot so they never cover the curve.
struct MetricChart: View {
    let points: [MetricPoint]
    let window: ChartWindow
    var yDomain: ClosedRange<Double>?
    var showsSecondary = true
    var formatAxis: (Double) -> String

    private var visible: ArraySlice<MetricPoint> { points.suffix(window.rawValue) }

    private var domain: ClosedRange<Double> {
        if let yDomain { return yDomain }
        let peak = visible.map { max($0.primary, showsSecondary ? $0.secondary : 0) }.max() ?? 0
        return 0...niceCeiling(max(peak * 1.15, 1))
    }

    var body: some View {
        let now = points.last?.date ?? Date()
        let start = now.addingTimeInterval(-Double(window.rawValue))

        Chart {
            ForEach(visible) { point in
                AreaMark(
                    x: .value("Time", point.date),
                    y: .value("Value", min(point.primary, domain.upperBound))
                )
                .foregroundStyle(
                    .linearGradient(
                        colors: [Theme.Palette.accent.opacity(0.28), Theme.Palette.accent.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Time", point.date),
                    y: .value("Value", min(point.primary, domain.upperBound)),
                    series: .value("Series", "primary")
                )
                .foregroundStyle(Theme.Palette.accent)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)

                if showsSecondary {
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Value", min(point.secondary, domain.upperBound)),
                        series: .value("Series", "secondary")
                    )
                    .foregroundStyle(Theme.Palette.accentSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.2))
                    .interpolationMethod(.monotone)
                }
            }
        }
        .chartXScale(domain: start...now)
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: xTicks(start: start, end: now)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Palette.gridLine)
                AxisValueLabel(verticalSpacing: 6) {
                    if let date = value.as(Date.self) {
                        Text(verbatim: xLabel(for: date, now: now))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 2)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Palette.gridLine)
                AxisValueLabel(horizontalSpacing: 4) {
                    if let number = value.as(Double.self) {
                        Text(verbatim: formatAxis(number))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot
                .padding(.top, 8)
                .padding(.leading, 6)
                .padding(.trailing, 10)
                .padding(.bottom, 10)
                .clipped()
        }
        .animation(nil, value: points.count)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .accessibilityHidden(true)
    }

    private func xTicks(start: Date, end: Date) -> [Date] {
        (0...4).map { start.addingTimeInterval(Double(window.rawValue) * Double($0) / 4) }
    }

    private func xLabel(for date: Date, now: Date) -> String {
        let seconds = Int((now.timeIntervalSince(date)).rounded())
        if seconds <= 1 { return String(localized: "Now") }
        if seconds < 120 { return String(localized: "\(seconds) sec") }
        return String(localized: "\(seconds / 60) min")
    }

    private func niceCeiling(_ value: Double) -> Double {
        let exponent = pow(10, floor(log10(value)))
        let fraction = value / exponent
        let nice: Double = fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 4 ? 4 : fraction <= 5 ? 5 : 10
        return nice * exponent
    }
}
