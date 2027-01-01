#if os(iOS)
import SwiftUI
import TurnikEngine

// Экран паузы на телефоне — перенос из PlayerClient.tsx (блок `isPaused && !showExit && !showInfo`):
// шапка «ПАУЗА + время», карточка «где я», «вся тренировка», «сделано», «продолжить», выходы вторым планом.
// Не перенесено: «Свернуть — открыть профиль» (профиля в новом приложении ещё нет).
// «Изменить тренировку» открывает редактор текущего занятия (отдых, подходы), как на экране тренировки.

struct PhonePause: View {
    @ObservedObject var m: Model
    @State private var askFinish = false
    @State private var soundSheet = false
    @State private var swapSheet = false
    @State private var logSheet = false
    @State private var askExit = false
    /// Какой записанный подход правится / удаляется (номер в списке результатов движка).
    @State private var editIndex: Int?
    @State private var editText = ""
    @State private var removeIndex: Int?
    @State private var planEdit = false

    private let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    private let card = Color(red: 0.078, green: 0.078, blue: 0.106)
    private let chip = Color(red: 0.110, green: 0.110, blue: 0.149)
    private let ink = Color(red: 0.039, green: 0.039, blue: 0.059)
    private let green = Color(red: 0.18, green: 0.835, blue: 0.451)
    private let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    private let accent = Color(red: 1.0, green: 0.42, blue: 0.208)
    private let secondary = Color(red: 0.596, green: 0.596, blue: 0.651)
    private let tertiary = Color(red: 0.604, green: 0.604, blue: 0.647)

    private var plan: [PlanStep] { m.plan }
    private var sumMode: Bool { plan.indices.contains(idx) && plan[idx].isSum && plan[idx].phase == .main }
    private var setsMode: Bool { plan.indices.contains(idx) && plan[idx].bySets && plan[idx].phase == .main }
    private var idx: Int { min(m.state.stepIndex, max(0, plan.count - 1)) }

    var body: some View {
        let sm = m.screenModel()
        ScrollView {
            VStack(spacing: 14) {
                header(sm)
                resume
                if m.pulseLost {
                    Button { haptic(.click); m.retryPulse() } label: { Label(tr("Вернуть пульс"), systemImage: "heart.text.square").font(.system(size: 14, weight: .bold)).frame(maxWidth: .infinity, minHeight: 44) }
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1.5)).accessibilityIdentifier("pulse-retry")
                }
                if !sumMode { PrefToggle(title: tr("Автопауза через 3 минуты"), key: WorkoutPrefs.autoPause, id: "autopause").padding(.horizontal, 4) }   // «Сумма» длится сколько угодно
                if setsMode || sumMode, m.state.phase == .exercise {
                    Button(sumMode ? tr("Пропустить упражнение") : plan[idx].isLadder ? tr("Пропустить") : tr("Пропустить подход")) { m.act(.resumed); m.act(.skipped(reps: 0)) }
                        .font(.system(size: 14, weight: .bold)).frame(minHeight: 44).accessibilityIdentifier("sets-skip")
                }
                doneList
                actions
                wholeWorkout
                exits
            }
            .frame(maxWidth: 460).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24).frame(maxWidth: .infinity)
        }
        .background(bg.ignoresSafeArea()).foregroundStyle(Color(red: 0.941, green: 0.941, blue: 0.961))
        .confirmationDialog(tr("Завершить тренировку?"), isPresented: $askFinish, titleVisibility: .visible) {
            Button(tr("Завершить тренировку")) { m.act(.finished) }
            Button(tr("Отмена"), role: .cancel) {}
        } message: { Text(tr("Засчитаем сделанное (калории по факту).")) }
        .confirmationDialog(tr("Выйти без сохранения?"), isPresented: $askExit, titleVisibility: .visible) {
            Button(tr("Выйти без сохранения"), role: .destructive) { m.act(.discarded) }
            Button(tr("Отмена"), role: .cancel) {}
        } message: {
            Text(m.watchRunningWorkout
                 ? tr("Тренировка идёт на часах: завершать её нужно на часах, иначе запись в «Здоровье» останется незакрытой. Здесь можно свернуть тренировку.")
                 : tr("Ничего не запишется в историю и профиль."))
        }
        .alert(tr("Повторы"), isPresented: Binding(get: { editIndex != nil }, set: { if !$0 { editIndex = nil } })) {
            TextField(tr("Сколько сделано"), text: $editText).keyboardType(.numberPad)
            Button(tr("Сохранить")) { if let i = editIndex, let v = Int(editText), v > 0, m.state.results.indices.contains(i) {
                    let n = m.state.results[i].sides   // вписывают всего, храним на сторону
                    m.act(n == 2 && v > 1 ? .sideRepsSet(index: i, left: (v + 1) / 2, right: v / 2) : .resultEdited(index: i, reps: (v + n - 1) / n))
                }; editIndex = nil }
            Button(tr("Отмена"), role: .cancel) { editIndex = nil }
        }
        .confirmationDialog(tr("Удалить подход?"), isPresented: Binding(get: { removeIndex != nil }, set: { if !$0 { removeIndex = nil } }), titleVisibility: .visible) {
            Button(tr("Удалить"), role: .destructive) { if let i = removeIndex { m.act(.resultRemoved(index: i)) }; removeIndex = nil }
            Button(tr("Отмена"), role: .cancel) { removeIndex = nil }
        } message: { Text(tr("Он не попадёт в итог тренировки.")) }
    }

    /// «ПАУЗА», где я и на чём стою — по центру (макет владельца); полоска и время — там же.
    private func header(_ sm: WorkoutScreenModel) -> some View {
        let text = sm.totalRounds > 1 ? tf("КРУГ %@/%@ · %@ из %@", sm.round, sm.totalRounds, sm.stepNo, sm.totalSteps) : tf("%@ из %@", sm.stepNo, sm.totalSteps)
        let current = sm.resting && !sm.nextName.isEmpty ? sm.nextName : sm.name
        let share = sm.totalSteps > 0 ? min(1, Double(sm.stepNo) / Double(sm.totalSteps)) : 0
        return VStack(spacing: 6) {
            Text(tr("ПАУЗА")).font(.system(size: 13, weight: .heavy)).tracking(3).foregroundStyle(accent).accessibilityIdentifier("status")
            HStack(spacing: 8) {
                Text(text).accessibilityIdentifier("progress")
                Text(mmss(sm.elapsed)).monospacedDigit()
            }.font(.system(size: 14, weight: .semibold)).foregroundStyle(secondary)
            Text(current).font(.display(34)).textCase(.uppercase).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7).accessibilityIdentifier("step")
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(border)
                    Capsule().fill(accent).frame(width: g.size.width * share)
                }
            }.frame(height: 4).padding(.horizontal, 40)
        }.padding(.top, 6)
    }

    private func panel<C: View>(_ pad: EdgeInsets = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16), @ViewBuilder _ c: () -> C) -> some View {
        c().padding(pad).frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(border, lineWidth: 1))
    }

    private func caption(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 10.9, weight: .heavy)).tracking(0.9).foregroundStyle(secondary)
    }

    /// «Сумма» — всё общее число, а не первая порция.
    private func count(_ s: PlanStep) -> String { s.openReps || (s.toMax && s.phase == .main) ? tr("макс") : s.isSum && s.type == .reps && (s.targetReps ?? 0) > 0 ? tf("всего %@", s.targetReps ?? 0) : s.type == .time ? tf("%@ с", s.duration) : s.reps > 0 ? "\(s.totalReps)" : tr("макс") }

    private var wholeWorkout: some View {
        let main = plan.enumerated().filter { $0.element.phase == .main }
        return panel(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)) {
            VStack(alignment: .leading, spacing: 10) {
                caption(main.contains { $0.element.isSum }
                    ? tf("Вся тренировка · %@ %@", main.count, plural(main.count, tr("упражнение"), tr("упражнения"), tr("упражнений")))
                    : tf("Вся тренировка · %@ %@", main.count, plural(main.count, tr("подход"), tr("подхода"), tr("подходов"))))
                VStack(spacing: 5) {
                    ForEach(main, id: \.offset) { i, s in
                        let now = i == idx
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)").frame(minWidth: 22, alignment: .leading).foregroundStyle(now ? accent : tertiary).fontWeight(now ? .black : .semibold)
                            Text(s.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(now ? Color(red: 0.941, green: 0.941, blue: 0.961) : secondary).fontWeight(now ? .heavy : .semibold)
                            Text(count(s)).foregroundStyle(now ? accent : secondary).fontWeight(.heavy)
                        }.font(.system(size: 13.1)).monospacedDigit().opacity(i < idx ? 0.45 : 1)
                    }
                }
            }
        }.accessibilityIdentifier("plan-list")
    }

    /// Засчитанное по упражнениям, а не построчно: одно упражнение — одна строка, подходы числами. Число нажимается и правится.
    @ViewBuilder private var doneList: some View {
        let done = Array(m.state.results.enumerated().filter { $0.element.phase == .main && !$0.element.skipped })
        let names = done.reduce(into: [String]()) { if !$0.contains($1.element.name) { $0.append($1.element.name) } }
        if !done.isEmpty {
            panel {
                VStack(alignment: .leading, spacing: 10) {
                    caption(tf("Сделано · %@", done.count)).accessibilityIdentifier("done-list")
                    ForEach(Array(names.enumerated()), id: \.element) { n, name in
                        let sets = done.filter { $0.element.name == name }
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(name).font(.system(size: 15, weight: .semibold))
                                FlowLayout(spacing: 6) {
                                    ForEach(Array(sets.enumerated()), id: \.element.offset) { k, item in
                                        let r = item.element
                                        Button { if r.reps > 0 || plan.contains(where: { $0.id == r.id && $0.openReps }) { editText = r.reps > 0 ? "\(r.totalReps)" : ""; editIndex = item.offset } } label: {
                                            Text(r.reps > 0 ? "\(r.totalReps)" : tf("%@ с", r.seconds)).font(.system(size: 14, weight: .black)).monospacedDigit()
                                                .frame(minWidth: 48, minHeight: 44).padding(.horizontal, 4)
                                                .background(chip, in: Capsule()).overlay(Capsule().stroke(border, lineWidth: 1.5))
                                        }.accessibilityIdentifier(k == 0 ? "done-edit-\(n)" : "done-edit-\(n)-\(k)").accessibilityLabel(tr("Изменить повторы")).accessibilityValue(r.reps > 0 ? "\(r.totalReps)" : "\(r.seconds)")
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Button { removeIndex = sets.last?.offset } label: {
                                Image(systemName: "trash").font(.system(size: 15, weight: .bold)).foregroundStyle(secondary).frame(width: 44, height: 44)
                            }.accessibilityIdentifier("done-remove-\(n)").accessibilityLabel(tr("Удалить подход"))
                        }
                    }
                }
            }
        }
    }

    private var resume: some View {
        VStack(spacing: 8) {
            if m.idlePaused {
                Text(tr("Пауза: долго не было нажатия")).font(.system(size: 14, weight: .medium)).foregroundStyle(secondary).accessibilityIdentifier("idle-note")
            }
            resumeButton
        }
    }

    private var resumeButton: some View {
        Button { haptic(.start); m.act(.resumed) } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.fill").font(.system(size: 20, weight: .heavy))
                Text(tr("Продолжить тренировку")).font(.system(size: 17, weight: .heavy))
            }.foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: 60).background(accent, in: RoundedRectangle(cornerRadius: 18))
        }.accessibilityIdentifier("resume")
    }

    /// Изменить тренировку, разминка, журнал, звук, свернуть — «пилюлями» в одну-две строки.
    private var actions: some View {
        VStack(spacing: 6) {
            FlowLayout(spacing: 8) {
                if !plan.isEmpty {
                    pillButton(tr("Изменить тренировку"), icon: "pencil", id: "edit-workout") { planEdit = true }
                        .sheet(isPresented: $planEdit) { PlanEditorSheet(m: m).presentationDetents([.large]) }
                }
                if m.planInput?.workoutId != nil {
                    pillButton(tr("Разминка и заминка"), icon: "arrow.triangle.2.circlepath", id: "pause-routines") { swapSheet = true }
                        .sheet(isPresented: $swapSheet) { RoutineSwapSheet(m: m).presentationDetents([.large]) }
                }
                pillButton(tr("Журнал тренировки"), icon: "list.bullet.rectangle", id: "workout-log-open") { logSheet = true }
                    .sheet(isPresented: $logSheet) { WorkoutLog(m: m).presentationDetents([.medium, .large]) }
                pillButton(tr("Настройки"), icon: "gearshape", id: "sound-settings") { soundSheet = true }
                    .sheet(isPresented: $soundSheet) { WorkoutSettings(piano: m.vocalVoice != nil).presentationDetents([.large]) }
                // Свернуть: вернуться к каталогу, не теряя тренировку; вернуться можно карточкой «Продолжить» наверху списка.
                pillButton(tr("Свернуть"), icon: "arrow.down.right.and.arrow.up.left", id: "minimize") { m.minimized = true }
            }
        }.frame(maxWidth: .infinity)
    }

    private func pillButton(_ title: String, icon: String, id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: icon).font(.system(size: 13, weight: .bold)); Text(title).font(.system(size: 13, weight: .bold)) }
                .padding(.horizontal, 14).frame(minHeight: 44).background(card, in: Capsule()).overlay(Capsule().stroke(border, lineWidth: 1.5))
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private var exits: some View {
        VStack(spacing: 8) {
            Button { askFinish = true } label: {
                HStack(spacing: 8) { Image(systemName: "flag.checkered").font(.system(size: 14, weight: .bold)); Text(tr("Завершить тренировку досрочно")).font(.system(size: 14.4, weight: .bold)) }
                    .foregroundStyle(green).frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(green, lineWidth: 1.5))
            }.accessibilityIdentifier("finish")
            Text(tr("Засчитаем сделанное (калории по факту).")).font(.system(size: 11.2, weight: .medium)).foregroundStyle(secondary)
            Button { askExit = true } label: {
                HStack(spacing: 8) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)); Text(tr("Выйти без сохранения")).font(.system(size: 14.4, weight: .bold)) }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(border, lineWidth: 1.5))
            }.accessibilityIdentifier("discard")
            Text(tr("Ничего не запишется в историю и профиль.")).font(.system(size: 11.2, weight: .medium)).foregroundStyle(secondary)
        }.foregroundStyle(Color(red: 0.941, green: 0.941, blue: 0.961))
    }
}

/// Вся тренировка списком прямо с экрана упражнения, без паузы: что сделано, что идёт и что впереди.
struct WholeWorkoutSheet: View {
    @ObservedObject var m: Model
    let onEdit: () -> Void
    @Environment(\.dismiss) private var dismiss

    private func count(_ s: PlanStep) -> String {
        if s.isSum, let l = sumLeft(m.state).first(where: { $0.id == s.id }) { return tf("осталось %@ из %@", l.left, l.goal) }
        if s.phase == .main, s.toMax || s.openReps { return tr("макс") }
        return s.type == .reps ? "\(s.isLadder ? s.targetReps ?? s.reps : s.reps * s.sides)" : tf("%@ с", s.duration)
    }
    /// Круг или подход, если их несколько.
    private func mark(_ i: Int) -> String {
        guard let r = setMark(m.plan, at: i) else { return "" }
        return r.kind == .round ? tf("Круг %@/%@", r.number, r.total) : r.kind == .set ? tf("Подход %@/%@", r.number, r.total) : tf("%@ из %@", r.number, r.total)
    }

    var body: some View {
        let now = m.state.stepIndex, resting = m.state.phase == .rest && !m.state.repeatsStep
        NavigationStack {
            ScrollViewReader { p in
                List {
                    ForEach([PlanStep.Phase.warmup, .main, .cooldown], id: \.self) { ph in
                        let rows = m.plan.indices.filter { m.plan[$0].phase == ph }
                        if !rows.isEmpty {
                            Section(ph == .warmup ? tr("Разминка") : ph == .cooldown ? tr("Заминка") : tr("Основная часть")) {
                                ForEach(rows, id: \.self) { i in
                                    let s = m.plan[i], here = i == now && !resting
                                    let done = s.isSum ? sumLeft(m.state).first { $0.id == s.id }?.left == 0 : i < now || (i == now && resting)
                                    HStack(spacing: 10) {
                                        Image(systemName: done ? "checkmark.circle.fill" : here ? "play.circle.fill" : "circle")
                                            .foregroundStyle(done ? T.good : here ? T.accent : T.textSecondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(s.name).fontWeight(here ? .bold : .regular)
                                            let t = mark(i)
                                            if !t.isEmpty { Text(t).font(.caption).foregroundStyle(T.textSecondary) }
                                        }
                                        Spacer(minLength: 8)
                                        Text(count(s)).monospacedDigit().foregroundStyle(T.textSecondary)
                                    }.opacity(done ? 0.55 : 1).id(i).accessibilityElement(children: .combine).accessibilityIdentifier("whole-\(i)")
                                }
                            }
                        }
                    }
                }.onAppear { p.scrollTo(now, anchor: .center) }
            }
            .navigationTitle(tr("Вся тренировка")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Изменить")) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onEdit() } }.accessibilityIdentifier("edit-plan") }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("whole-done") }
            }
        }.preferredColorScheme(.dark)
    }
}
#endif
