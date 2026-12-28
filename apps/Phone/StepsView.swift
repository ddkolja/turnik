import Charts
import SwiftUI
import TurnikEngine

/// Шаги: сегодня с целью и последние две недели. Число берётся из «Здоровья» (часы и телефон вместе) и с датчика iPhone,
/// растёт на ходу и не зависит от сети; сервер хранит историю.
/// Цель человек меняет здесь (по умолчанию 10 000).
struct StepsView: View {
    @ObservedObject private var activity = ActivitySync.shared
    @State private var goal = 10000
    @State private var error = ""
    @State private var period = Period.week
    @State private var hours: [(hour: Date, steps: Int)] = []
    private enum Period: Hashable { case day, week, month }
    private let green = Color(red: 0.19, green: 0.82, blue: 0.35)

    private var rows: [(key: String, date: Date, day: StepDay)] {
        let cal = Calendar.current
        let t = cal.startOfDay(for: Date())
        return (0..<30).compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: t) else { return nil }
            let k = ActivitySync.key(d)
            return (k, d, activity.day(k))
        }
    }

    var body: some View {
        let now = rows.first?.day ?? StepDay(), today = now.steps
        List {
            Section {
                VStack(spacing: 6) {
                    ZStack {
                        Circle().stroke(T.border, lineWidth: 12)
                        Circle().trim(from: 0, to: min(1, Double(today) / Double(max(1, goal)))).stroke(green, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 2) {
                            Text("\(today)").font(.system(size: 40, weight: .bold)).monospacedDigit().accessibilityIdentifier("steps-today")
                            Text(tr("шагов сегодня")).font(.footnote).foregroundStyle(T.textSecondary)
                        }
                    }.frame(width: 190, height: 190).padding(.vertical, 8)
                }.frame(maxWidth: .infinity).listRowBackground(Color.clear)
                HStack {
                    cell(km(now.meters), tr("км"), "steps-distance")
                    cell("\(now.kcal)", tr("активных ккал"), "steps-kcal")
                    cell("\(now.floors)", tr("этажей"), "steps-floors")
                }
                Stepper(value: $goal, in: 1000...50000, step: 500) {
                    HStack { Text(tr("Цель на день")); Spacer(); Text("\(goal)").foregroundStyle(T.textSecondary).monospacedDigit() }
                }
                .accessibilityIdentifier("steps-goal")
                .onChange(of: goal) { _, v in
                    guard v != activity.stepGoal else { return }
                    Task { await save(v) }
                }
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            Section {
                Picker(tr("Период"), selection: $period) {
                    Text(tr("День")).tag(Period.day); Text(tr("Неделя")).tag(Period.week); Text(tr("Месяц")).tag(Period.month)
                }.pickerStyle(.segmented).accessibilityIdentifier("steps-period")
                chart.frame(height: 180).padding(.vertical, 4)
            }
            Section(tr("По дням")) {
                ForEach(rows.prefix(14), id: \.key) { r in
                    HStack {
                        Text(r.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)).foregroundStyle(T.textSecondary)
                        Spacer()
                        if r.day.meters > 0 { Text(tf("%@ км", km(r.day.meters))).font(.footnote).foregroundStyle(T.textSecondary).monospacedDigit() }
                        Text("\(r.day.steps)").monospacedDigit().fontWeight(.semibold).foregroundStyle(r.day.steps >= goal ? green : T.text)
                    }
                }
            }
        }
        .navigationTitle(tr("Шаги"))
        .task {
            await activity.openSteps()
            await activity.refresh(); goal = activity.stepGoal
            hours = await activity.hourlyToday()
            // Часы пишут в «Здоровье» порциями: пока экран открыт, перечитываем.
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)); await activity.readHealth(); hours = await activity.hourlyToday() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in activity.startSensor(); Task { await activity.readHealth() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in activity.startSensor(); Task { await activity.readHealth() } }
    }

    @ViewBuilder private var chart: some View {
        if period == .day {
            Chart(hours, id: \.hour) { h in
                BarMark(x: .value("h", h.hour, unit: .hour), y: .value("steps", h.steps)).foregroundStyle(green)
            }
            .chartXScale(domain: Calendar.current.startOfDay(for: Date())...Calendar.current.startOfDay(for: Date()).addingTimeInterval(86400))
        } else {
            Chart {
                ForEach(rows.prefix(period == .week ? 7 : 30), id: \.key) { r in
                    BarMark(x: .value("d", r.date, unit: .day), y: .value("steps", r.day.steps))
                        .foregroundStyle(r.day.steps >= goal ? green : green.opacity(0.45))
                }
                RuleMark(y: .value("goal", goal)).foregroundStyle(T.textSecondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
            }
        }
    }

    private func km(_ meters: Int) -> String {
        (Double(meters) / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(AppLang.locale))
    }

    private func cell(_ value: String, _ title: String, _ id: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit().accessibilityIdentifier(id)
            Text(title).font(.caption).foregroundStyle(T.textSecondary)
        }.frame(maxWidth: .infinity)
    }

    private func save(_ v: Int) async {
        do { _ = try await API.shared.patchMe(JSONSerialization.data(withJSONObject: ["stepGoal": v])); error = ""; await activity.refresh() }
        catch { self.error = errorText(error) }
    }
}
