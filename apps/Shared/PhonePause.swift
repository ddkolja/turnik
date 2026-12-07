#if os(iOS)
import SwiftUI
import TurnikEngine

// Экран паузы на телефоне — перенос из PlayerClient.tsx (блок `isPaused && !showExit && !showInfo`):
// шапка «ПАУЗА + время», карточка «где я», «вся тренировка», «сделано», «продолжить», выходы вторым планом.
// Не перенесено: «Свернуть — открыть профиль» (профиля в новом приложении ещё нет).
// «Изменить тренировку» открывает редактор: правка своей тренировки действует со следующего запуска.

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
    @State private var editWorkout: String?
    @State private var editNote = ""

    private let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    private let card = Color(red: 0.078, green: 0.078, blue: 0.098)
    private let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    private let accent = Color(red: 1.0, green: 0.42, blue: 0.208)
    private let secondary = Color(red: 0.596, green: 0.596, blue: 0.651)
    private let tertiary = Color(red: 0.604, green: 0.604, blue: 0.647)

    private var plan: [PlanStep] { m.session.plan }
    private var idx: Int { min(m.state.stepIndex, max(0, plan.count - 1)) }

    var body: some View {
        let sm = m.screenModel()
        ScrollView {
            VStack(spacing: 14) {
                header(sm)
                position(sm)
                wholeWorkout
                doneList
                resume
                minimizeButton
                soundButton
                logButton
                editButton
                routinesButton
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
            Button(tr("Сохранить")) { if let i = editIndex, let v = Int(editText), v > 0 { m.act(.resultEdited(index: i, reps: v)) }; editIndex = nil }
            Button(tr("Отмена"), role: .cancel) { editIndex = nil }
        }
        .confirmationDialog(tr("Удалить подход?"), isPresented: Binding(get: { removeIndex != nil }, set: { if !$0 { removeIndex = nil } }), titleVisibility: .visible) {
            Button(tr("Удалить"), role: .destructive) { if let i = removeIndex { m.act(.resultRemoved(index: i)) }; removeIndex = nil }
            Button(tr("Отмена"), role: .cancel) { removeIndex = nil }
        } message: { Text(tr("Он не попадёт в итог тренировки.")) }
    }

    private func header(_ sm: WorkoutScreenModel) -> some View {
        HStack {
            HStack(spacing: 7) {
                Image(systemName: "pause.fill").font(.system(size: 12, weight: .heavy))
                Text(tr("ПАУЗА")).font(.system(size: 11.2, weight: .heavy)).tracking(1.5).accessibilityIdentifier("status")
            }.foregroundStyle(accent)
            Spacer()
            Text(mmss(sm.elapsed)).font(.system(size: 12.2, weight: .bold)).monospacedDigit().foregroundStyle(secondary)
        }.padding(.top, 4)
    }

    private func panel<C: View>(_ pad: EdgeInsets = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16), @ViewBuilder _ c: () -> C) -> some View {
        c().padding(pad).frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(border, lineWidth: 1))
    }

    private func caption(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 10.9, weight: .heavy)).tracking(0.9).foregroundStyle(secondary)
    }

    private func position(_ sm: WorkoutScreenModel) -> some View {
        let text = sm.totalRounds > 1 ? tf("КРУГ %@/%@ · %@ из %@", sm.round, sm.totalRounds, sm.stepNo, sm.totalSteps) : tf("%@ из %@", sm.stepNo, sm.totalSteps)
        let current = sm.resting && !sm.nextName.isEmpty ? sm.nextName : sm.name
        let share = sm.totalSteps > 0 ? min(1, Double(sm.stepNo) / Double(sm.totalSteps)) : 0
        return panel(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16)) {
            VStack(alignment: .leading, spacing: 5) {
                caption(text).accessibilityIdentifier("progress")
                Text(current).font(.system(size: 20, weight: .black)).accessibilityIdentifier("step")
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(border)
                        Capsule().fill(accent).frame(width: g.size.width * share)
                    }
                }.frame(height: 6).padding(.top, 8)
            }
        }
    }

    private func count(_ s: PlanStep) -> String { s.type == .time ? tf("%@ с", s.duration) : s.reps > 0 ? "\(s.reps)" : tr("макс") }

    private var wholeWorkout: some View {
        let main = plan.enumerated().filter { $0.element.phase == .main }
        return panel(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)) {
            VStack(alignment: .leading, spacing: 10) {
                caption(tf("Вся тренировка · %@ %@", main.count, plural(main.count, tr("подход"), tr("подхода"), tr("подходов"))))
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
                                Text(name).font(.system(size: 13.1, weight: .semibold))
                                FlowLayout(spacing: 6) {
                                    ForEach(Array(sets.enumerated()), id: \.element.offset) { k, item in
                                        let r = item.element
                                        Button { if r.reps > 0 { editText = "\(r.reps)"; editIndex = item.offset } } label: {
                                            Text(r.reps > 0 ? "\(r.reps)" : tf("%@ с", r.seconds)).font(.system(size: 14, weight: .black)).monospacedDigit()
                                                .foregroundStyle(accent).frame(minWidth: 36, minHeight: 32).padding(.horizontal, 4)
                                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(border, lineWidth: 1))
                                        }.accessibilityIdentifier(k == 0 ? "done-edit-\(n)" : "done-edit-\(n)-\(k)").accessibilityLabel(tr("Изменить повторы")).accessibilityValue(r.reps > 0 ? "\(r.reps)" : "\(r.seconds)")
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Button { removeIndex = sets.last?.offset } label: {
                                Image(systemName: "trash").font(.system(size: 13, weight: .bold)).foregroundStyle(secondary).frame(width: 36, height: 32)
                            }.accessibilityIdentifier("done-remove-\(n)").accessibilityLabel(tr("Удалить подход"))
                        }
                    }
                }
            }
        }
    }

    private var resume: some View {
        Button { haptic(.start); m.act(.resumed) } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.fill").font(.system(size: 20, weight: .heavy))
                Text(tr("Продолжить тренировку")).font(.system(size: 17, weight: .heavy))
            }.foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 17).background(accent, in: RoundedRectangle(cornerRadius: 16))
        }.accessibilityIdentifier("resume")
    }

    @ViewBuilder private var editButton: some View {
        if let wid = m.planInput?.workoutId, UUID(uuidString: wid) != nil {
            VStack(spacing: 6) {
                Button {
                    Task {
                        do {
                            let d = try await API.shared.workout(id: wid)
                            if d.own { editWorkout = wid; editNote = "" } else { editNote = tr("Системную тренировку изменить нельзя — в списке тренировок удерживайте нажатой нужную и выберите «Сделать копию».") }
                        } catch { editNote = error.localizedDescription }
                    }
                } label: {
                    HStack(spacing: 8) { Image(systemName: "pencil").font(.system(size: 14, weight: .bold)); Text(tr("Изменить тренировку")).font(.system(size: 14.4, weight: .bold)) }
                        .frame(maxWidth: .infinity).padding(.vertical, 13).background(card, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
                }.accessibilityIdentifier("edit-workout")
                if !editNote.isEmpty { Text(editNote).font(.system(size: 11.2, weight: .medium)).foregroundStyle(secondary).multilineTextAlignment(.center).accessibilityIdentifier("edit-note") }
            }
            .sheet(item: Binding(get: { editWorkout.map(EditId.init) }, set: { editWorkout = $0?.id })) { t in
                WorkoutEditor(workoutId: t.id) { editNote = tr("Сохранено. Изменения вступят со следующего запуска.") }
            }
        }
    }
    private struct EditId: Identifiable { let id: String }

    @ViewBuilder private var routinesButton: some View {
        if m.planInput?.workoutId != nil {
            Button { swapSheet = true } label: {
                HStack(spacing: 8) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 13, weight: .bold)); Text(tr("Разминка и заминка")).font(.system(size: 14.4, weight: .bold)) }
                    .foregroundStyle(secondary).frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
            }.accessibilityIdentifier("pause-routines")
            .sheet(isPresented: $swapSheet) { RoutineSwapSheet(m: m).presentationDetents([.large]) }
        }
    }

    /// Свернуть: вернуться к каталогу, не теряя тренировку; вернуться можно карточкой «Продолжить» наверху списка.
    private var logButton: some View {
        Button { logSheet = true } label: {
            HStack(spacing: 8) { Image(systemName: "list.bullet.rectangle").font(.system(size: 13, weight: .bold)); Text(tr("Журнал тренировки")).font(.system(size: 14.4, weight: .bold)) }
                .foregroundStyle(secondary).frame(maxWidth: .infinity, minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }.accessibilityIdentifier("workout-log-open")
        .sheet(isPresented: $logSheet) { WorkoutLog(m: m).presentationDetents([.medium, .large]) }
    }

    private var soundButton: some View {
        Button { soundSheet = true } label: {
            HStack(spacing: 8) { Image(systemName: "speaker.wave.2").font(.system(size: 13, weight: .bold)); Text(tr("Звук")).font(.system(size: 14.4, weight: .bold)) }
                .foregroundStyle(secondary).frame(maxWidth: .infinity, minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
        }.accessibilityIdentifier("sound-settings")
        .sheet(isPresented: $soundSheet) { SoundSettings().presentationDetents([.large]) }
    }

    private var minimizeButton: some View {
        Button { m.minimized = true } label: {
            HStack(spacing: 8) { Image(systemName: "arrow.down.right.and.arrow.up.left").font(.system(size: 13, weight: .bold)); Text(tr("Свернуть")).font(.system(size: 14.4, weight: .bold)) }
                .foregroundStyle(secondary).frame(maxWidth: .infinity, minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
        }.accessibilityIdentifier("minimize")
    }

    private var exits: some View {
        VStack(spacing: 8) {
            Rectangle().fill(border).frame(height: 1).padding(.bottom, 6)
            Button { askFinish = true } label: {
                HStack(spacing: 8) { Image(systemName: "flag.checkered").font(.system(size: 14, weight: .bold)); Text(tr("Завершить тренировку досрочно")).font(.system(size: 14.4, weight: .bold)) }
                    .frame(maxWidth: .infinity).padding(.vertical, 13).background(card, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
            }.accessibilityIdentifier("finish")
            Text(tr("Засчитаем сделанное (калории по факту).")).font(.system(size: 11.2, weight: .medium)).foregroundStyle(secondary)
            Button { askExit = true } label: {
                HStack(spacing: 8) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)); Text(tr("Выйти без сохранения")).font(.system(size: 14.4, weight: .bold)) }
                    .foregroundStyle(secondary).frame(maxWidth: .infinity).padding(.vertical, 13)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
            }.accessibilityIdentifier("discard")
            Text(tr("Ничего не запишется в историю и профиль.")).font(.system(size: 11.2, weight: .medium)).foregroundStyle(secondary)
        }.foregroundStyle(Color(red: 0.941, green: 0.941, blue: 0.961))
    }
}
#endif
