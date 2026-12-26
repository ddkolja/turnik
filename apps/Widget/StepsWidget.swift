import WidgetKit
import SwiftUI
import HealthKit

/// Шаги на циферблате часов: сколько пройдено сегодня и сколько до цели. Шаги читаются из «Здоровья», цель — из общей группы приложения.
/// Виджет живёт отдельно от приложения: язык берёт у часов.
private let ru = Locale.preferredLanguages.first?.hasPrefix("ru") ?? true

struct StepsEntry: TimelineEntry { let date: Date; let steps: Int; let goal: Int }

struct StepsProvider: TimelineProvider {
    static let group = "group.net.dieza.turnik"
    private var goal: Int { (UserDefaults(suiteName: Self.group)?.object(forKey: "stepGoal") as? Int) ?? 10000 }

    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: Date(), steps: 6500, goal: 10000) }
    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        Task { completion(StepsEntry(date: Date(), steps: await Self.todaySteps(), goal: goal)) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        Task {
            let e = StepsEntry(date: Date(), steps: await Self.todaySteps(), goal: goal)
            completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(15 * 60))))
        }
    }

    static func todaySteps() async -> Int {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return 0 }
        let store = HKHealthStore()
        let start = Calendar.current.startOfDay(for: Date())
        return await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: Date()), options: .cumulativeSum) { _, s, _ in
                cont.resume(returning: Int((s?.sumQuantity()?.doubleValue(for: .count()) ?? 0).rounded()))
            }
            store.execute(q)
        }
    }
}

struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let e: StepsEntry
    private var progress: Double { min(1, Double(e.steps) / Double(max(1, e.goal))) }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(ru ? "Шаги" : "Steps", systemImage: "figure.walk").font(.caption2)
                Text("\(e.steps)").font(.title3.weight(.semibold)).monospacedDigit()
                ProgressView(value: progress)
            }
        case .accessoryInline:
            Text("\(Image(systemName: "figure.walk")) \(e.steps)")
        default:
            Gauge(value: progress) { Image(systemName: "figure.walk") } currentValueLabel: { Text("\(e.steps)").font(.system(size: 13)).minimumScaleFactor(0.5) }
                .gaugeStyle(.accessoryCircular)
        }
    }
}

@main struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TurnikSteps", provider: StepsProvider()) { e in
            StepsWidgetView(e: e).containerBackground(.black, for: .widget)
        }
        .configurationDisplayName(ru ? "Шаги" : "Steps")
        .description(ru ? "Шаги за день и цель." : "Steps today and your goal.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
