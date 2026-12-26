import SwiftUI

// «Прогресс»: календарь месяца с листанием, тренировки месяца (или выбранного дня), результат сделанной тренировки.

private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; c.locale = AppLang.locale; return c }

private func fmt(_ pattern: String) -> DateFormatter {
    let f = DateFormatter(); f.locale = AppLang.locale; f.dateFormat = pattern; return f
}
private var monthTitleFmt: DateFormatter { fmt("LLLL yyyy") }
private var dateTimeFmt: DateFormatter { fmt("d MMMM, HH:mm") }
private var rowFmt: DateFormatter { fmt("d MMM, HH:mm") }

struct MonthProgressView: View {
    let rows: [HistoryRow]
    @State private var shift = 0
    @State private var day: Int?
    @ObservedObject private var activity = ActivitySync.shared

    private var first: Date { cal.date(byAdding: .month, value: shift, to: cal.date(from: cal.dateComponents([.year, .month], from: Date()))!)! }
    private var daysInMonth: Int { cal.range(of: .day, in: .month, for: first)!.count }
    private var lead: Int { (cal.component(.weekday, from: first) + 5) % 7 } // Пн = 0
    private var inMonth: [HistoryRow] { rows.filter { cal.isDate($0.startedAt, equalTo: first, toGranularity: .month) } }
    private var byDay: [Int: Int] { Dictionary(grouping: inMonth, by: { cal.component(.day, from: $0.startedAt) }).mapValues(\.count) }
    private var shown: [HistoryRow] { inMonth.filter { day == nil || cal.component(.day, from: $0.startedAt) == day } }
    private var minutes: Int { inMonth.reduce(0) { $0 + $1.durationSec } / 60 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { shift -= 1; day = nil } label: { Image(systemName: "chevron.left").frame(width: 34, height: 34) }.accessibilityLabel(tr("Прошлый месяц")).accessibilityIdentifier("cal-prev")
                Spacer()
                Text(monthTitleFmt.string(from: first).capitalized).font(.system(size: 17, weight: .heavy)).accessibilityIdentifier("cal-title")
                Spacer()
                Button { shift += 1; day = nil } label: { Image(systemName: "chevron.right").frame(width: 34, height: 34) }.disabled(shift >= 0).accessibilityLabel(tr("Следующий месяц")).accessibilityIdentifier("cal-next")
            }.foregroundStyle(T.text)
            HStack {
                ForEach([tr("Пн"), tr("Вт"), tr("Ср"), tr("Чт"), tr("Пт"), tr("Сб"), tr("Вс")], id: \.self) { Text($0).frame(maxWidth: .infinity).font(.system(size: 11, weight: .bold)).foregroundStyle(T.textSecondary) }
            }
            let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(0..<(lead + daysInMonth), id: \.self) { i in
                    if i < lead { Color.clear.frame(height: 38) } else { cell(i - lead + 1) }
                }
            }
            Text(summary).font(.system(size: 13)).foregroundStyle(T.textSecondary).accessibilityIdentifier("cal-summary")
            if shown.isEmpty {
                Text(day == nil ? tr("В этом месяце тренировок нет") : tr("В этот день тренировок нет")).foregroundStyle(T.textSecondary).font(.subheadline).accessibilityIdentifier("month-empty")
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { n, r in
                NavigationLink { SessionResultView(row: r) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.workoutName ?? tr("Тренировка")).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text)
                            Text("\(rowFmt.string(from: r.startedAt)) · \(durationText(r.durationSec))" + (r.kcal.map { tf(" · %@ ккал", $0) } ?? "")).font(.caption).foregroundStyle(T.textSecondary)
                        }
                        Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
                    }.padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
                }.buttonStyle(.plain).accessibilityIdentifier("month-row-\(n)")
            }
        }
        .padding(14).background(T.surface.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
        .task { await activity.refresh() }
    }

    private var summary: String {
        let d = byDay.count
        return d == 0 ? tr("Активных дней нет") : tf("%@ %@ · %@ %@ · %@ мин", d, plural(d, tr("активный день"), tr("активных дня"), tr("активных дней")), inMonth.count, plural(inMonth.count, tr("тренировка"), tr("тренировки"), tr("тренировок")), minutes)
    }

    private func steps(_ d: Int) -> Int {
        guard let date = cal.date(byAdding: .day, value: d - 1, to: first) else { return 0 }
        return activity.days[ActivitySync.key(date)]?.steps ?? 0
    }
    /// Полоска шагов дня под числом: заполнена на долю цели, полная — цель достигнута.
    @ViewBuilder private func stepsBar(_ d: Int) -> some View {
        let s = steps(d)
        if s > 0 {
            GeometryReader { g in
                Capsule().fill(Color.green.opacity(s >= activity.stepGoal ? 1 : 0.6)).frame(width: g.size.width * min(1, CGFloat(s) / CGFloat(max(1, activity.stepGoal))), height: 3)
            }.frame(height: 3).padding(.horizontal, 6).padding(.bottom, 3)
        }
    }
    private func dayValue(_ d: Int, _ n: Int) -> String {
        [n > 0 ? tf("тренировок: %@", n) : "", steps(d) > 0 ? tf("шагов: %@", steps(d)) : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func cell(_ d: Int) -> some View {
        let n = byDay[d] ?? 0
        let isToday = shift == 0 && cal.component(.day, from: Date()) == d
        let selected = day == d
        return Button { day = (day == d || n == 0) ? nil : d } label: {
            Text("\(d)").font(.system(size: 14, weight: n > 0 ? .heavy : .regular)).monospacedDigit()
                .frame(maxWidth: .infinity).frame(height: 38)
                .foregroundStyle(n > 0 ? .white : T.textSecondary)
                .background(n > 0 ? T.accent.opacity(selected ? 1 : 0.7) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(isToday ? T.accent : Color.clear, lineWidth: 1.5))
                .overlay(alignment: .bottom) { stepsBar(d) }
        }.buttonStyle(.plain).accessibilityIdentifier("cal-day-\(d)").accessibilityValue(dayValue(d, n)).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Сделанная тренировка: итог (время, упражнения, ккал, пульс) и результаты по упражнениям.
struct SessionResultView: View {
    @State private var current: HistoryRow
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss
    init(row: HistoryRow) { _current = State(initialValue: row) }
    private var row: HistoryRow { current }
    private var key: UUID? { row.clientKey.flatMap(UUID.init(uuidString:)) }
    /// График есть у тренировок, которые вёл этот телефон: на сервер замеры не уходят.
    private var pulse: [PulsePoint] {
        key.flatMap { UserDefaults.standard.data(forKey: "pulse.\($0)") }.flatMap { try? JSONDecoder().decode([PulsePoint].self, from: $0) } ?? []
    }
    private var done: [HistoryExerciseRow] { row.exercises.filter { !($0.skipped ?? false) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(row.workoutName ?? tr("Тренировка")).font(.system(size: 24, weight: .heavy)).accessibilityIdentifier("session-title")
                Text(dateTimeFmt.string(from: row.startedAt)).foregroundStyle(T.textSecondary).accessibilityIdentifier("session-date")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    stat(tr("ВРЕМЯ"), String(format: "%d:%02d", row.durationSec / 60, row.durationSec % 60), "session-time")
                    stat(tr("УПРАЖНЕНИЙ"), "\(done.count)", "session-count")
                    stat(tr("ККАЛ"), row.kcal.map { $0 > 0 ? "\($0)" : "—" } ?? "—", "session-kcal")
                    stat(tr("ПУЛЬС"), row.hrAvg.map { "\($0)" } ?? "—", "session-hr")
                }
                if let key, let m = Model.live, m.canContinue(key) {
                    Button { dismiss(); m.continueFinished(key) } label: { Label(tr("Продолжить тренировку"), systemImage: "play.fill").frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.borderedProminent).tint(T.accent).accessibilityIdentifier("session-continue")
                }
                if pulse.count > 1 {
                    VStack(alignment: .leading, spacing: 8) { Text(tr("Пульс")).font(.system(size: 15, weight: .bold)); PulseChart(points: pulse, height: 140) }.accessibilityIdentifier("session-pulse")
                }
                if row.exercises.isEmpty, row.workoutId != nil { Text(tr("Без упражнений основной части")).foregroundStyle(T.textSecondary) }
                ForEach(Array(row.exercises.enumerated()), id: \.offset) { n, x in
                    HStack(alignment: .firstTextBaseline) {
                        Text(x.name).foregroundStyle((x.skipped ?? false) ? T.textSecondary : T.text).strikethrough(x.skipped ?? false)
                        Spacer()
                        Text((x.skipped ?? false) ? tr("пропущено") : line(x)).foregroundStyle(T.textSecondary).monospacedDigit()
                    }.font(.system(size: 15)).padding(.vertical, 4).accessibilityElement(children: .combine).accessibilityIdentifier("session-ex-\(n)")
                    Divider().overlay(T.border)
                }
                if let key { PublishBlock(workout: key) }
            }.padding(16)
        }
        .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Тренировка")).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Править")) { editing = true }.accessibilityIdentifier("session-edit") } }
        .task { if let key { Publisher.shared.known(key, visibility: row.postVisibility ?? "") } }
        .sheet(isPresented: $editing) {
            SessionEditView(row: current, onChanged: { if let key { UserDefaults.standard.set(true, forKey: "edited.\(key)") }; Task { await refresh() } }, onDeleted: { editing = false; dismiss() })
        }
    }

    /// Свежая запись с сервера после правки.
    private func refresh() async {
        if let fresh = try? await API.shared.history().first(where: { $0.id == current.id }) { current = fresh }
    }

    private func stat(_ t: String, _ v: String, _ id: String) -> some View {
        VStack(spacing: 4) {
            Text(v).font(.system(size: 22, weight: .black)).monospacedDigit().accessibilityIdentifier(id)
            Text(t).font(.system(size: 10, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 12).background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
    }

    private func line(_ x: HistoryExerciseRow) -> String {
        let reps = x.reps.map(String.init).joined(separator: " · ")
        guard let top = x.weights.filter({ $0 > 0 }).max() else { return reps }
        return reps + " · " + (top.rounded() == top ? "\(Int(top))" : String(format: "%.1f", top)) + tr(" кг")
    }
}
