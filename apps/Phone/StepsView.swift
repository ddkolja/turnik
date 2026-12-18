import SwiftUI

/// Шаги: сегодня с целью и последние две недели. Шаги считают часы и телефон и пишут в «Здоровье»; сюда они приходят с сервера.
/// Цель человек меняет здесь (по умолчанию 10 000).
struct StepsView: View {
    @ObservedObject private var activity = ActivitySync.shared
    @State private var goal = 10000
    @State private var error = ""
    private let green = Color(red: 0.19, green: 0.82, blue: 0.35)

    private var rows: [(key: String, date: Date, steps: Int)] {
        let cal = Calendar.current
        let t = cal.startOfDay(for: Date())
        return (0..<14).compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: t) else { return nil }
            let k = ActivitySync.key(d)
            return (k, d, activity.days[k]?.steps ?? 0)
        }
    }

    var body: some View {
        let today = rows.first?.steps ?? 0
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
            Section(tr("По дням")) {
                ForEach(rows, id: \.key) { r in
                    HStack {
                        Text(r.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)).foregroundStyle(T.textSecondary)
                        Spacer()
                        Text("\(r.steps)").monospacedDigit().fontWeight(.semibold).foregroundStyle(r.steps >= goal ? green : T.text)
                    }
                }
            }
        }
        .navigationTitle(tr("Шаги"))
        .task { await activity.refresh(); goal = activity.stepGoal }
    }

    private func save(_ v: Int) async {
        do { _ = try await API.shared.patchMe(JSONSerialization.data(withJSONObject: ["stepGoal": v])); error = ""; await activity.refresh() }
        catch { self.error = errorText(error) }
    }
}
