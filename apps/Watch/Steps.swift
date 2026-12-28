import SwiftUI
import HealthKit
import WidgetKit

/// Шаги на часах: считают сами часы и пишут в «Здоровье»; здесь они читаются и показываются, а за последнюю неделю уходят на сервер
/// (часы главные, телефон не нужен). Цель берётся с сервера (по умолчанию 10 000, человек меняет).
@MainActor
final class StepsModel: ObservableObject {
    static let shared = StepsModel()
    struct Day: Identifiable { let id: String; let date: Date; var steps: Int; var kcal: Int }
    @Published private(set) var days: [Day] = []
    @Published private(set) var goal = UserDefaults.standard.object(forKey: "stepGoal") as? Int ?? 10000
    var today: Int { days.last?.steps ?? 0 }
    /// Шаги за сегодня на начало тренировки; пока тренировки нет — nil.
    @Published private(set) var workoutBase: Int?
    var workoutSteps: Int { max(0, today - (workoutBase ?? today)) }
    func workout(active: Bool) {
        if active, workoutBase == nil { workoutBase = today; Task { await start() } }
        else if !active, workoutBase != nil { workoutBase = nil }
    }

    private let store = HKHealthStore()
    private var queries: [HKStatisticsCollectionQuery] = []
    private var steps: [String: Double] = [:], kcal: [String: Double] = [:]
    private var started = false

    static func key(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    func start() async {
        await loadGoal()
        guard !started, HKHealthStore.isHealthDataAvailable(),
              let st = HKQuantityType.quantityType(forIdentifier: .stepCount), let en = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else { return }
        started = true
        do { try await store.requestAuthorization(toShare: [], read: [st, en]) } catch { started = false; return }
        watch(st, .count()) { [weak self] in self?.steps = $0 }
        watch(en, .kilocalorie()) { [weak self] in self?.kcal = $0 }
    }

    /// Живой запрос: результат приходит сразу и обновляется при каждом новом шаге.
    private func watch(_ type: HKQuantityType, _ unit: HKUnit, _ set: @escaping @MainActor @Sendable ([String: Double]) -> Void) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard let from = cal.date(byAdding: .day, value: -6, to: today) else { return }
        let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: nil, options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
        let handler: @Sendable (HKStatisticsCollectionQuery, HKStatisticsCollection?, Error?) -> Void = { _, res, _ in
            guard let res else { return }
            var out: [String: Double] = [:]
            res.enumerateStatistics(from: from, to: Date()) { s, _ in out[StepsModel.key(s.startDate)] = s.sumQuantity()?.doubleValue(for: unit) ?? 0 }
            Task { @MainActor in set(out); self.rebuild() }
        }
        q.initialResultsHandler = handler
        q.statisticsUpdateHandler = { q, _, res, e in handler(q, res, e) }
        store.execute(q)
        queries.append(q)
    }

    private func rebuild() {
        let cal = Calendar.current
        let t = cal.startOfDay(for: Date())
        days = (0..<7).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: t) else { return nil }
            let k = Self.key(d)
            return Day(id: k, date: d, steps: Int((steps[k] ?? 0).rounded()), kcal: Int((kcal[k] ?? 0).rounded()))
        }
        push()
        let group = UserDefaults(suiteName: "group.net.dieza.turnik")   // число для виджета, когда «Здоровье» закрыто
        group?.set(today, forKey: "stepsToday"); group?.set(Date(), forKey: "stepsAt")
        if Date().timeIntervalSince(lastReload) > 300 { lastReload = Date(); WidgetCenter.shared.reloadAllTimelines() }
    }
    private var lastReload = Date.distantPast

    private var lastPush = Date.distantPast
    private func push() {
        guard Net.signedIn, Date().timeIntervalSince(lastPush) > 300 else { return }
        lastPush = Date()
        let rows = days.filter { $0.steps > 0 || $0.kcal > 0 }.map { ["date": $0.id, "steps": $0.steps, "calories": $0.kcal] as [String: Any] }
        guard !rows.isEmpty, let body = try? JSONSerialization.data(withJSONObject: ["days": rows]) else { return }
        Task { _ = try? await Net.call("POST", "v1/activity", body: body) }
    }

    private func loadGoal() async {
        struct R: Decodable { var stepGoal: Int }
        guard Net.signedIn, let d = try? await Net.call("GET", "v1/activity"), let r = try? JSONDecoder().decode(R.self, from: d), r.stepGoal > 0 else { return }
        goal = r.stepGoal
        UserDefaults.standard.set(r.stepGoal, forKey: "stepGoal")
        UserDefaults(suiteName: "group.net.dieza.turnik")?.set(r.stepGoal, forKey: "stepGoal")   // цель для виджета на циферблате
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Экран шагов: за сегодня с целью и последние семь дней.
struct WatchSteps: View {
    @StateObject private var s = StepsModel.shared
    private let green = Color(red: 0.19, green: 0.82, blue: 0.35)

    var body: some View {
        let progress = min(1, Double(s.today) / Double(max(1, s.goal)))
        ScrollView {
            VStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 8)
                    Circle().trim(from: 0, to: progress).stroke(green, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(s.today)").font(.system(size: 28, weight: .semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("steps-today")
                        Text(tf("из %@", "\(s.goal)")).font(.system(size: 11)).foregroundStyle(Color(white: 0.56))
                    }
                }
                .frame(width: 110, height: 110)
                ForEach(s.days.reversed().dropFirst()) { d in
                    HStack {
                        Text(d.date, format: .dateTime.weekday(.abbreviated).day()).font(.system(size: 12)).foregroundStyle(Color(white: 0.56))
                        Spacer()
                        Text("\(d.steps)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(d.steps >= s.goal ? green : .white)
                    }
                }
            }.padding(.horizontal, 4)
        }
        .navigationTitle(tr("Шаги"))
        .containerBackground(Color.black, for: .navigation)
        .task { await s.start() }
    }
}

/// Доп. экран тренировки: шаги, сделанные с начала тренировки, и шаги за день.
struct WatchWorkoutSteps: View {
    @ObservedObject private var s = StepsModel.shared
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "figure.walk").font(.system(size: 16)).foregroundStyle(Color(red: 0.19, green: 0.82, blue: 0.35))
            Text("\(s.workoutSteps)").font(.system(size: 40, weight: .semibold)).monospacedDigit().accessibilityIdentifier("workout-steps")
            Text(tr("шагов на тренировке")).font(.system(size: 11)).foregroundStyle(Color(white: 0.56))
            Text(tf("за день: %@ из %@", "\(s.today)", "\(s.goal)")).font(.system(size: 11)).foregroundStyle(Color(white: 0.56)).padding(.top, 4)
        }
    }
}
