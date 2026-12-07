import SwiftUI
import Charts

/// Замер пульса: секунда тренировки (без пауз) и удары в минуту.
struct PulsePoint: Codable, Identifiable, Equatable {
    let t: Int
    let hr: Int
    var id: Int { t }
}

/// Пульс за всю тренировку.
struct PulseChart: View {
    let points: [PulsePoint]
    let height: CGFloat

    var body: some View {
        let low = max(0, (points.map(\.hr).min() ?? 60) - 10), high = (points.map(\.hr).max() ?? 160) + 10
        Chart(points) {
            LineMark(x: .value(tr("время"), Double($0.t) / 60), y: .value(tr("пульс"), $0.hr))
                .foregroundStyle(T.heart).interpolationMethod(.monotone)
        }
        .chartYScale(domain: low...high)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let m = v.as(Double.self) { Text("\(Int(m))\u{2032}") } } } }
        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
        .frame(height: height)
        .accessibilityElement().accessibilityLabel(tr("График пульса")).accessibilityIdentifier("summary-pulse-chart")
    }
}
