import SwiftUI
import TurnikEngine

// «Изменить тренировку» посреди занятия: перенос из PlayerClient.tsx (окно настроек плеера: «Убрать разминку/заминку»,
// «Что осталось в тренировке», круги, общий отдых, замена, добавление, перестановка, пропуск).
// Правки идут событиями журнала (EventKind.planEdited) и действуют на оставшиеся круги; часы получают их тем же путём.

extension ExerciseRow {
    var spec: ExerciseSpec {
        ExerciseSpec(id: id, nameRu: nameRu, nameEn: nameEn, exerciseType: exerciseType, defaultReps: defaultReps,
                     defaultDurationSec: defaultDurationSec, perSide: perSide, sideMode: perSide == true ? "EACH" : nil)
    }
}

extension ExerciseItem {
    var spec: ExerciseSpec {
        ExerciseSpec(id: id, nameRu: nameRu, nameEn: nameEn, exerciseType: exerciseType, defaultReps: defaultReps,
                     defaultDurationSec: defaultDurationSec, perSide: perSide, sideMode: perSide == true ? "EACH" : nil, isWeighted: isWeighted)
    }
}

struct PlanEditorSheet: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var picking: Pick?
    @State private var globalRest = 30
    @State private var askRestore = false
    @State private var saveState = ""   // "", "saving", "saved", текст ошибки
    @State private var detail: String?   // упражнение, открытое для правки
    @State private var editsAtOpen: [PlanEdit] = []   // правки, бывшие до открытия окна: к ним возвращает «Отменить»
    @State private var askCancel = false
    @State private var recorded: (name: String, indices: [Int])?   // уже записанные подходы убранного упражнения

    private struct Detail: Identifiable { let id: String }
    private enum Pick: Identifiable {
        case replace(String), add(String)
        var id: String { switch self { case .replace(let x): return "r\(x)"; case .add(let x): return "a\(x)" } }
    }

    private var plan: [PlanStep] { m.state.plan.isEmpty ? m.session.plan : m.state.plan }
    /// Первый шаг впереди: на отдыхе текущий уже сделан.
    private var from: Int { min(m.state.phase == .rest ? m.state.stepIndex + 1 : m.state.stepIndex, plan.count) }
    private var ahead: ArraySlice<PlanStep> { from < plan.count ? plan[from...] : [] }
    private var current: PlanStep? { plan.indices.contains(m.state.stepIndex) ? plan[m.state.stepIndex] : nil }
    private var mainRounds: Int { plan.first { $0.phase == .main }?.totalSets ?? 1 }
    private var remaining: [PlanStep] {
        var seen = Set<String>(); var out: [PlanStep] = []
        for s in ahead where s.phase == .main && !s.exerciseId.isEmpty && seen.insert(s.exerciseId).inserted { out.append(s) }
        return out
    }
    private func go(_ e: PlanEdit) { m.act(.planEdited(e)) }
    /// Оставшаяся основная часть идёт «по подходам».
    private var bySets: Bool { ahead.contains { $0.phase == .main && $0.bySets } }

    /// Убрать упражнение из тренировки. Если его подходы уже записаны, спросить, убирать ли и их
    /// (владелец, 18.12: убранное упражнение оставалось засчитанным).
    private func remove(_ ex: String, dismissAfter: Bool = false) {
        let name = plan.first { $0.exerciseId == ex && $0.phase == .main }?.name ?? ""
        let done = m.state.results.enumerated().filter { $0.element.phase == .main && !$0.element.skipped && $0.element.name == name }.map(\.offset)
        go(.removeExercise(exerciseId: ex, phase: .main))
        if done.isEmpty { if dismissAfter { dismiss() } } else { recorded = (name, done) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if ahead.contains(where: { $0.phase == .warmup }) {
                        Button(tr("Убрать разминку")) { go(.removePhase(.warmup)); dismiss() }.accessibilityIdentifier("pe-rm-warmup")
                    }
                    if ahead.contains(where: { $0.phase == .cooldown }) {
                        Button(tr("Убрать заминку")) { go(.removePhase(.cooldown)); dismiss() }.accessibilityIdentifier("pe-rm-cooldown")
                    }
                }
                if let cur = current, cur.phase == .main, !cur.exerciseId.isEmpty, m.state.phase == .exercise || m.state.phase == .intro {
                    Section(tr("Это упражнение")) {
                        Button(tr("Заменить упражнение")) { picking = .replace(cur.exerciseId) }.accessibilityIdentifier("pe-replace-current")
                        Button(tr("Добавить упражнение после этого")) { picking = .add(cur.exerciseId) }.accessibilityIdentifier("pe-add-current")
                        if let next = ahead.first(where: { $0.phase == .main && $0.setIndex == cur.setIndex && $0.exerciseId != cur.exerciseId }) {
                            Button("⇅ " + tr("Поменять местами со следующим")) { go(.swap(a: cur.exerciseId, b: next.exerciseId, phase: .main)); dismiss() }
                                .accessibilityIdentifier("pe-swap-next")
                        }
                        if m.state.phase == .exercise {
                            Button(tr("Пропустить упражнение")) { m.act(.skipped(reps: m.reps)); dismiss() }.accessibilityIdentifier("pe-skip")
                        }
                        Button(tr("Убрать из тренировки"), role: .destructive) { remove(cur.exerciseId, dismissAfter: true) }
                            .accessibilityIdentifier("pe-remove-current")
                    }
                }
                if ahead.contains(where: { $0.phase == .main }) {
                    Section(tr("Формат")) {
                        Picker(tr("Формат"), selection: Binding(get: { bySets }, set: { go(.setBySets($0)) })) {
                            Text(tr("По кругам")).tag(false); Text(tr("По подходам")).tag(true)
                        }.pickerStyle(.segmented).accessibilityIdentifier("pe-format")
                        Text(tr("Сделанное остаётся в зачёте.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                }
                if !bySets, plan.contains(where: { $0.phase == .main }) {
                    Section(tr("Кругов в тренировке")) {
                        Stepper(value: Binding(get: { mainRounds }, set: { go(.setRounds($0)) }), in: 1...30) {
                            Text("\(mainRounds)").monospacedDigit()
                        }.accessibilityIdentifier("pe-rounds")
                        Text(tr("«+» добавляет ещё один круг, «−» убирает лишние.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                    Section(tr("Отдых у всех")) {
                        SecondsField(title: tr("Отдых после каждого упражнения"), value: Binding(get: { globalRest }, set: { globalRest = $0; go(.globalRest($0)) }), id: "pe-global-rest")
                        RestPresets(values: [0, 15, 30, 45, 60, 90, 120], current: m.state.restAll, idPrefix: "pe-global") { globalRest = $0; go(.globalRest($0)) }
                        Text(tr("Одно значение всем упражнениям сразу. Любое число можно вбить; у отдельного упражнения ниже можно поставить своё.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                    if let cycleRest = m.state.cycleRestNow {
                        Section(tr("Отдых между кругами")) {
                            SecondsField(title: tr("Между кругами"), value: Binding(get: { cycleRest }, set: { go(.setCycleRest($0)) }), step: 10, id: "pe-cycle-rest")
                            RestPresets(values: [0, 30, 60, 90, 120, 180], current: cycleRest, idPrefix: "pe-cycle") { go(.setCycleRest($0)) }
                        }
                    }
                }
                if !remaining.isEmpty {
                    Section(tr("Что осталось в тренировке")) {
                        ForEach(Array(remaining.enumerated()), id: \.element.exerciseId) { i, s in row(s, i) }
                    }
                }
                Section {
                    Button(tr("Вернуть тренировку как была")) { askRestore = true }.accessibilityIdentifier("pe-restore")
                    if m.planInput?.workoutId.flatMap({ UUID(uuidString: $0) }) != nil {
                        Button { Task { await saveToWorkout() } } label: {
                            Text(saveState == "saving" ? tr("Сохраняю…") : saveState == "saved" ? tr("Сохранено в тренировку") : tr("Сохранить в тренировку"))
                        }.disabled(saveState == "saving").accessibilityIdentifier("pe-save")
                        if !saveState.isEmpty, saveState != "saving", saveState != "saved" {
                            Text(saveState).font(.caption).foregroundStyle(T.textSecondary).accessibilityIdentifier("pe-save-note")
                        }
                    }
                } footer: { Text(tr("«Сохранить» меняет саму тренировку навсегда; без него правки действуют только в этом занятии.")) }
            }
            .confirmationDialog(tr("Вернуть тренировку в исходный вид?"), isPresented: $askRestore, titleVisibility: .visible) {
                Button(tr("Вернуть как была"), role: .destructive) { go(.restore); dismiss() }
                Button(tr("Отмена"), role: .cancel) {}
            } message: { Text(tr("Все правки этого занятия пропадут; сделанное останется сделанным.")) }
            .scrollContentBackground(.hidden).background(T.bg).scrollDismissesKeyboard(.immediately)
            .navigationTitle(tr("Изменить тренировку")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { askCancel = true } label: { Image(systemName: "xmark") }.accessibilityIdentifier("pe-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("pe-done") }
            }
            .confirmationDialog(recorded.map { tf("«%@» уже записано: %@", $0.name, $0.indices.count) } ?? "", isPresented: Binding(get: { recorded != nil }, set: { if !$0 { recorded = nil } }), titleVisibility: .visible) {
                Button(tr("Убрать и записанное"), role: .destructive) {
                    for i in (recorded?.indices ?? []).sorted(by: >) { m.act(.resultRemoved(index: i)) }
                    recorded = nil; dismiss()
                }.accessibilityIdentifier("pe-remove-recorded")
                Button(tr("Оставить записанное"), role: .cancel) { recorded = nil; dismiss() }
            } message: { Text(tr("Убрать из тренировки и уже записанные подходы этого упражнения?")) }
            .confirmationDialog(tr("Отменить правки?"), isPresented: $askCancel, titleVisibility: .visible) {
                Button(tr("Отменить правки"), role: .destructive) { cancelEdits() }.accessibilityIdentifier("pe-cancel-ok")
                Button(tr("Продолжить правку"), role: .cancel) {}
            } message: { Text(tr("Всё, что вы поменяли в этом окне, вернётся как было.")) }
            .sheet(item: Binding(get: { detail.map { Detail(id: $0) } }, set: { detail = $0?.id })) { d in detailSheet(d.id) }
            .sheet(item: $picking) { p in
                ExercisePicker(similarTo: { if case .replace(let x) = p { return x } else { return nil } }()) { e in
                    switch p {
                    case .replace(let x): go(.replace(exerciseId: x, phase: .main, with: e.spec))
                    case .add(let x): go(.add(after: x, phase: .main, exercise: e.spec))
                    }
                    dismiss()
                }
            }
            .onAppear {
                editsAtOpen = m.session.events.compactMap { if case .planEdited(let e) = $0.kind { return e } else { return nil } }
                globalRest = m.state.restAll ?? plan.first(where: { $0.phase == .main && $0.restSec > 0 })?.restSec ?? 30 }
        }
        .accessibilityIdentifier("plan-editor")
    }

    /// Записать текущий план в саму тренировку (только своя; чужую сервер не примет — тогда подсказываем сделать копию).
    private func saveToWorkout() async {
        guard let wid = m.planInput?.workoutId, UUID(uuidString: wid) != nil else { return }
        saveState = "saving"
        do {
            let d = try await API.shared.workout(id: wid)
            guard d.own else { saveState = tr("Это не ваша тренировка: сначала сделайте копию в списке тренировок."); return }
            var seen = Set<String>(); var rows: [[String: Any]] = []
            for st in plan where st.phase == .main && !st.exerciseId.isEmpty && seen.insert(st.exerciseId).inserted {
                let sets = st.bySets && st.type == .reps ? st.volumeSets : st.setsTotal ?? 1
                var r: [String: Any] = ["exerciseId": st.exerciseId, "phase": "MAIN", "sets": sets, "restSec": st.restSec]
                if st.type == .time { r["durationSec"] = st.duration } else { r["reps"] = st.reps }
                rows.append(r)
            }
            for it in d.items where it.phase != "MAIN" {
                var r: [String: Any] = ["exerciseId": it.exerciseId, "phase": it.phase, "sets": it.sets ?? 1]
                if let v = it.reps { r["reps"] = v }; if let v = it.durationSec { r["durationSec"] = v }; if let v = it.restSec { r["restSec"] = v }
                rows.append(r)
            }
            let body = try JSONSerialization.data(withJSONObject: ["name": d.name, "cycles": mainRounds, "cycleRestSec": d.cycleRestSec, "format": bySets ? "SETS_REPS" : "CIRCUIT",
                                                                    "restBetweenExerciseSec": d.restBetweenExerciseSec, "items": rows])
            try await API.shared.updateWorkout(id: wid, body: body)
            saveState = "saved"
        } catch { saveState = errorText(error) }
    }

    @ViewBuilder private func row(_ s: PlanStep, _ i: Int) -> some View {
        let ex = s.exerciseId
        let sets = s.bySets && s.type == .reps ? s.volumeSets : ahead.filter { $0.exerciseId == ex && $0.setIndex == s.setIndex }.map { ($0.setsTotal ?? 1) }.max() ?? 1
        HStack(spacing: 8) {
            Button { detail = ex } label: {
                HStack {
                    Text(s.name).foregroundStyle(T.text).fontWeight(.semibold).lineLimit(2)
                    Spacer()
                    Text((sets > 1 ? "\(sets) × " : "× ") + (s.type == .reps ? "\(s.reps)" : "\(s.duration) " + tr("с")))
                        .foregroundStyle(T.textSecondary).monospacedDigit()
                    if !s.bySets { Text("· \(s.restSec) " + tr("с")).font(.caption).foregroundStyle(T.textSecondary).monospacedDigit() }
                }
            }.buttonStyle(.plain).accessibilityIdentifier("pe-item-\(ex)")
            Button { if i > 0 { go(.move(from: ex, to: remaining[i - 1].exerciseId, phase: .main)) } } label: { Image(systemName: "arrow.up") }
                .disabled(i == 0).accessibilityIdentifier("pe-up-\(ex)").buttonStyle(.borderless)
            Button { if i + 1 < remaining.count { go(.move(from: ex, to: remaining[i + 1].exerciseId, phase: .main)) } } label: { Image(systemName: "arrow.down") }
                .disabled(i + 1 >= remaining.count).accessibilityIdentifier("pe-down-\(ex)").buttonStyle(.borderless)
        }
        .swipeActions { Button(tr("Убрать"), role: .destructive) { remove(ex) } }
    }

    /// Окно правки одного упражнения: те же поля, что в списке тренировки до старта.
    @ViewBuilder private func detailSheet(_ ex: String) -> some View {
        if let s = remaining.first(where: { $0.exerciseId == ex }) {
            let sets = s.bySets && s.type == .reps ? s.volumeSets : ahead.filter { $0.exerciseId == ex && $0.setIndex == s.setIndex }.map { ($0.setsTotal ?? 1) }.max() ?? 1
            ExerciseEditSheet(
                exerciseId: ex, name: s.name, isTime: s.type == .time, perSide: s.sides == 2,
                sets: Binding(get: { sets }, set: { go(.setSets(exerciseId: ex, phase: .main, total: $0)) }),
                value: Binding(get: { s.type == .reps ? s.reps : s.duration },
                               set: { s.type == .reps ? go(.setReps(exerciseId: ex, phase: .main, reps: $0)) : go(.setDuration(exerciseId: ex, phase: .main, seconds: $0)) }),
                rest: Binding(get: { s.restSec }, set: { go(.setRest(exerciseId: ex, phase: .main, seconds: $0)) }),
                onReplace: { picking = .replace(ex) },
                onRemove: { remove(ex) })
            .presentationDetents([.large])
        }
    }

    /// «Отменить»: вернуть тренировку к виду на момент открытия окна (восстановить исходную и повторить прежние правки).
    private func cancelEdits() {
        go(.restore)
        for e in editsAtOpen { go(e) }
        dismiss()
    }
}
