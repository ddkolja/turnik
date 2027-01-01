#if os(iOS)
import SwiftUI
import StoreKit
import TurnikEngine

/// Итог тренировки на телефоне: цифры крупно, что сделано по упражнениям, статус записи, «Готово» в зоне большого пальца.
/// Идущая и итоговая тренировка всегда тёмные: палитра фиксирована, не зависит от темы системы.
private enum S {
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let surface = Color(red: 0.078, green: 0.078, blue: 0.106)
    static let ink = bg
    static let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    static let text = Color(red: 0.941, green: 0.941, blue: 0.961)
    static let dim = Color(red: 0.62, green: 0.62, blue: 0.67)
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.208)
    static let good = Color(red: 0.18, green: 0.835, blue: 0.451)
    static let warn = Color(red: 1.0, green: 0.624, blue: 0.263)
    static let heart = Color(red: 1, green: 0.30, blue: 0.43)
}

struct PhoneSummary: View {
    @ObservedObject var m: Model
    @State private var fav = false
    @State private var favLoaded = false
    @State private var carried = false
    @State private var compare: (now: HistoryRow, was: HistoryRow)?

    /// Дата и время на языке приложения (а не системы).
    private var dateText: String {
        let f = DateFormatter(); f.locale = AppLang.locale; f.setLocalizedDateFormatFromTemplate("d MMMM HH:mm")
        return f.string(from: .now)
    }

    private var format: String { m.planInput?.formatCode ?? "" }

    /// Одинаковые упражнения схлопнуты в строку «3 подхода · 36 повторов · 20 кг» (иначе после четырёх кругов получается простыня).
    private struct Done: Identifiable { let id = UUID(); let name: String; var sets = 0; var reps = 0; var sec = 0; var weight = 0.0; var each: [Int] = [] }
    private var done: [Done] {
        var out: [Done] = []
        for (i, r) in m.state.results.enumerated() where r.phase == .main && !r.skipped {
            let w = m.resultWeights.indices.contains(i) ? m.resultWeights[i] : 0
            if let k = out.firstIndex(where: { $0.name == r.name }) {
                out[k].each.append(r.totalReps); out[k].sets += 1; out[k].reps += r.totalReps; out[k].sec += r.seconds; if w > 0 { out[k].weight = w }
            } else { out.append(Done(name: r.name, sets: 1, reps: r.totalReps, sec: r.seconds, weight: w, each: [r.totalReps])) }
        }
        return out
    }

    private func line(_ d: Done) -> String {
        var p: [String] = []
        if d.sets > 1 { p.append(tf("%@ подх.", d.sets)) }
        p.append(d.reps > 0 ? tf("%@ повт.", d.reps) : tf("%@ с", d.sec))
        // «Сумма» и подходы: сколько было в каждом (владелец, 31.12.2026).
        if d.sets > 1, d.reps > 0, ["VOLUME", "SETS_REPS", "LADDER"].contains(format) { p.append(portionsLine(d.each)) }
        if d.weight > 0 { p.append(tf("%@ кг", d.weight.formatted(.number.precision(.fractionLength(0...1))))) }
        return p.joined(separator: " · ")
    }

    private var shareText: String {
        let t = m.planTitle.isEmpty ? tr("Тренировка") : m.planTitle
        let dur = mmss(Int(m.state.summary.duration))
        var text = tf("«%@»: %@, упражнений: %@. Turnik", t, dur, done.count)
        for d in done { text += "\n\(d.name): \(line(d))" }
        if m.kcal > 0 { text += "\n\(m.kcal) " + tr("ккал") }
        return text
    }

    @Environment(\.requestReview) private var requestReview

    var body: some View {
        let sm = m.state.summary
        let none = done.isEmpty
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        Text(tr("ГОТОВО")).font(.system(size: 13, weight: .heavy)).tracking(3).foregroundStyle(S.accent).accessibilityIdentifier("status")
                        if !m.planTitle.isEmpty { Text(m.planTitle).font(.display(32)).textCase(.uppercase).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7) }
                        Text(dateText).font(.footnote).foregroundStyle(S.dim)
                    }.padding(.top, 8)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        stat(mmss(Int(sm.duration)), tr("время"), "clock", S.accent, id: "summary-duration")
                        stat("\(done.count)", tr("упражнений"), "dumbbell", S.good, id: "summary-count")
                        stat(m.kcal > 0 ? "\(m.kcal)" : "—", tr("ккал"), "flame", S.warn, id: "summary-kcal")
                        if let v = m.session.vitals, v.hrAvg > 0 {
                            stat("\(v.hrAvg) / \(v.hrMax)", tr("пульс средний / макс."), "heart.fill", S.heart, id: "summary-hr")
                        }
                    }
                    if !none, done.contains(where: { $0.reps > 0 }) {   // одни упражнения на время — повторов нет
                        HStack(alignment: .firstTextBaseline) {
                            Text(tr("повторов всего")).font(.system(size: 14, weight: .semibold)).foregroundStyle(S.dim)
                            Spacer(minLength: 8)
                            Text("\(done.reduce(0) { $0 + $1.reps })").font(.display(34)).foregroundStyle(S.good).accessibilityIdentifier("summary-reps")
                        }.padding(.horizontal, 16).padding(.vertical, 12).background(S.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if m.pulse.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("Пульс за тренировку")).font(.subheadline.weight(.bold)).foregroundStyle(S.dim)
                            PulseChart(points: m.pulse, height: 140)
                        }.padding(14).background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .environment(\.colorScheme, .dark)
                    }
                    if m.kcal == 0 {
                        Text(tr("Калории не посчитаны: нужны часы или доступ к «Здоровью»")).font(.footnote).foregroundStyle(S.dim).multilineTextAlignment(.center)
                    }

                    if !none {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tr("Что сделано")).font(.subheadline.weight(.bold)).foregroundStyle(S.dim).padding(.bottom, 8)
                            ForEach(done) { d in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(d.name).font(.body.weight(.semibold)).lineLimit(2)
                                    Spacer(minLength: 12)
                                    Text(line(d)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(S.dim)
                                }.padding(.vertical, 8)
                                if d.id != done.last?.id { Divider().overlay(S.border) }
                            }
                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityIdentifier("summary-list")
                    }
                    if let c = compare { RunCompareBlock(now: c.now, was: c.was).environment(\.colorScheme, .dark) }
                    if !none { carryBlock }
                    saveStatus(none)
                    if !none, let w = m.session.currentWorkout {
                        PublishBlock(workout: w).padding(14).background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .environment(\.colorScheme, .dark).tint(S.accent)
                    }
                }.padding(.horizontal, 18).padding(.bottom, 12)
            }
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    if m.planInput?.workoutId != nil {
                        Button { toggleFav() } label: {
                            Label(fav ? tr("В избранном") : tr("В избранное"), systemImage: fav ? "heart.fill" : "heart").frame(maxWidth: .infinity, minHeight: 34)
                        }.buttonStyle(.bordered).tint(fav ? Color(red: 1, green: 0.30, blue: 0.43) : S.dim).accessibilityIdentifier("summary-fav")
                    }
                    ShareLink(item: shareText) { Label(tr("Поделиться"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 34) }
                        .buttonStyle(.bordered).tint(S.dim).accessibilityIdentifier("summary-share")
                }
                Button { haptic(.success); m.act(.summaryDismissed) } label: {
                    Text(tr("Готово")).font(.system(size: 18, weight: .heavy)).foregroundStyle(S.ink)
                        .frame(maxWidth: .infinity, minHeight: 56).background(S.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }.buttonStyle(.plain).accessibilityIdentifier("done")
            }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 10)
        }
        .background(S.bg.ignoresSafeArea()).foregroundStyle(S.text)
        // Продолжали отложенную «Сумму»: её остаток обновляется сам, набранная до конца уходит из списка.
        .task {
            guard !done.isEmpty, m.planInput?.main.contains(where: { ($0.doneBefore ?? 0) > 0 }) == true else { return }
            let r = SumCarry.result(m)
            SumCarry.save(r); carried = r.contains { $0.left > 0 }
        }
        // Сравнение строится, когда запись уже на сервере: там же лежит и прошлый раз.
        .task(id: m.submitState == .saved) {
            guard m.submitState == .saved, let w = m.session.currentWorkout?.uuidString.lowercased(), let all = try? await API.shared.history(),
                  let now = all.first(where: { $0.clientKey?.lowercased() == w }), let was = now.previous(in: all) else { return }
            compare = (now, was)
        }
        // Оценить приложение просим один раз, после десятой тренировки, когда итог уже виден.
        .task {
            let d = UserDefaults.standard
            guard let w = m.session.currentWorkout, !done.isEmpty, !d.bool(forKey: "counted.\(w)") else { return }
            d.set(true, forKey: "counted.\(w)")
            let n = d.integer(forKey: "finishedCount") + 1
            d.set(n, forKey: "finishedCount")
            guard n >= 10, !d.bool(forKey: "reviewAsked") else { return }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            d.set(true, forKey: "reviewAsked")
            requestReview()
        }
        .task {
            guard let id = m.planInput?.workoutId, !favLoaded else { return }
            favLoaded = true
            fav = ((try? await API.shared.favoriteIDs("workouts")) ?? []).contains(id)
        }
    }

    /// «Сумма» не набрана: сделанное записано, остаток можно оставить на другой день.
    @ViewBuilder private var carryBlock: some View {
        let left = SumCarry.result(m).filter { $0.left > 0 }
        if !left.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Осталось")).font(.subheadline.weight(.bold)).foregroundStyle(S.dim)
                ForEach(left) { c in
                    HStack { Text(c.spec.nameRu).font(.body.weight(.semibold)); Spacer(minLength: 12); Text(tf("%@ из %@", c.left, c.goal)).monospacedDigit().foregroundStyle(S.dim) }
                }
                if carried { Label(tr("Остаток ждёт в «Сумме»"), systemImage: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(S.good).accessibilityIdentifier("sum-carried") }
                else {
                    Button { haptic(.success); SumCarry.save(SumCarry.result(m)); carried = true } label: { Text(tr("Продолжить в другой день")).frame(maxWidth: .infinity, minHeight: 34) }
                        .buttonStyle(.bordered).tint(S.accent).accessibilityIdentifier("sum-carry")
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(S.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func stat(_ value: String, _ label: String, _ icon: String, _ color: Color, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(color).padding(.bottom, 4).accessibilityHidden(true)
            Text(value).font(.display(34)).minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier(id)
            Text(label).font(.system(size: 12)).foregroundStyle(S.dim).lineLimit(2)
        }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(S.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Запись результата: идёт / на сервере / пока только на телефоне / сервер не принял / записывать нечего.
    @ViewBuilder private func saveStatus(_ none: Bool) -> some View {
        if none {
            Text(tr("Ни одного упражнения не сделано: в историю не записано")).font(.footnote.weight(.semibold)).foregroundStyle(S.dim)
                .multilineTextAlignment(.center).accessibilityIdentifier("submit-note")
        } else {
            switch m.submitState {
            case .sending:
                Label(tr("Сохраняем…"), systemImage: "arrow.triangle.2.circlepath").font(.footnote.weight(.semibold)).foregroundStyle(S.dim)
                    .accessibilityIdentifier("submit-note")
            case .saved:
                Label(tr("Сохранено на сервере"), systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(S.good)
                    .accessibilityIdentifier("submit-note")
            case .onDeviceOnly:
                warning(tr("Сохранено только на телефоне"), tr("Когда сеть появится, откройте Turnik, и всё отправится.")) {
                    Button { m.retrySubmit() } label: { Label(tr("Повторить сейчас"), systemImage: "arrow.clockwise").frame(minHeight: 44) }
                        .buttonStyle(.bordered).accessibilityIdentifier("submit-retry")
                }
            case .rejected:
                warning(tr("Сервер не принял тренировку"), tf("%@. Она осталась на телефоне, не удаляйте приложение.", m.submitNote)) { EmptyView() }
            }
        }
    }

    private func warning<Extra: View>(_ title: String, _ text: String, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.title3.weight(.bold)).foregroundStyle(S.warn)
            Text(text).font(.footnote).foregroundStyle(S.dim)
            extra()
        }.multilineTextAlignment(.center).padding(14).frame(maxWidth: .infinity).background(S.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .contain).accessibilityIdentifier("submit-note")
    }

    private func toggleFav() {
        guard let id = m.planInput?.workoutId else { return }
        let was = fav; fav.toggle()
        Task { do { fav = try await API.shared.toggleFavorite("workouts", id: id) } catch { fav = was } }
    }
}
#endif
