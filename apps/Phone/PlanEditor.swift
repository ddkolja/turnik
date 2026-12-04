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

struct PlanEditorSheet: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var picking: Pick?
    @State private var globalRest = 30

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
                        Button(tr("Убрать из тренировки"), role: .destructive) { go(.removeExercise(exerciseId: cur.exerciseId, phase: .main)); dismiss() }
                            .accessibilityIdentifier("pe-remove-current")
                    }
                }
                if plan.contains(where: { $0.phase == .main }) {
                    Section(tr("Кругов в тренировке")) {
                        Stepper(value: Binding(get: { mainRounds }, set: { go(.setRounds($0)) }), in: 1...30) {
                            Text("\(mainRounds)").monospacedDigit()
                        }.accessibilityIdentifier("pe-rounds")
                        Text(tr("«+» добавляет ещё один круг, «−» убирает лишние.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                    Section(tr("Отдых у всех")) {
                        Stepper(value: Binding(get: { globalRest }, set: { globalRest = $0; go(.globalRest($0)) }), in: 0...300, step: 5) {
                            Text(tf("%@ с", globalRest)).monospacedDigit()
                        }.accessibilityIdentifier("pe-global-rest")
                        Text(tr("Применяется ко всем следующим упражнениям сразу.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                }
                if !remaining.isEmpty {
                    Section(tr("Что осталось в тренировке")) {
                        ForEach(Array(remaining.enumerated()), id: \.element.exerciseId) { i, s in row(s, i) }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Изменить тренировку")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("pe-done") } }
            .sheet(item: $picking) { p in
                ExercisePicker { e in
                    switch p {
                    case .replace(let x): go(.replace(exerciseId: x, phase: .main, with: e.spec))
                    case .add(let x): go(.add(after: x, phase: .main, exercise: e.spec))
                    }
                    dismiss()
                }
            }
            .onAppear { globalRest = plan.first(where: { $0.phase == .main && $0.restSec > 0 })?.restSec ?? 30 }
        }
        .accessibilityIdentifier("plan-editor")
    }

    @ViewBuilder private func row(_ s: PlanStep, _ i: Int) -> some View {
        let ex = s.exerciseId
        let sets = ahead.filter { $0.exerciseId == ex && $0.setIndex == s.setIndex }.map { ($0.setsTotal ?? 1) }.max() ?? 1
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(s.name).fontWeight(.semibold)
                Spacer()
                Button { if i > 0 { go(.move(from: ex, to: remaining[i - 1].exerciseId, phase: .main)) } } label: { Image(systemName: "arrow.up") }
                    .disabled(i == 0).accessibilityIdentifier("pe-up-\(ex)").buttonStyle(.borderless)
                Button { if i + 1 < remaining.count { go(.move(from: ex, to: remaining[i + 1].exerciseId, phase: .main)) } } label: { Image(systemName: "arrow.down") }
                    .disabled(i + 1 >= remaining.count).accessibilityIdentifier("pe-down-\(ex)").buttonStyle(.borderless)
            }
            Stepper(value: Binding(get: { sets }, set: { go(.setSets(exerciseId: ex, phase: .main, total: $0)) }), in: 1...30) {
                Text(tf("подходов: %@", sets)).monospacedDigit()
            }.accessibilityIdentifier("pe-sets-\(ex)")
            if s.type == .reps {
                Stepper(value: Binding(get: { s.reps }, set: { go(.setReps(exerciseId: ex, phase: .main, reps: $0)) }), in: 1...999) {
                    Text(tf("повторов: %@", s.reps)).monospacedDigit()
                }.accessibilityIdentifier("pe-reps-\(ex)")
            } else {
                Stepper(value: Binding(get: { s.duration }, set: { go(.setDuration(exerciseId: ex, phase: .main, seconds: $0)) }), in: 5...1800, step: 5) {
                    Text(tf("секунды: %@", s.duration)).monospacedDigit()
                }.accessibilityIdentifier("pe-sec-\(ex)")
            }
            Stepper(value: Binding(get: { s.restSec }, set: { go(.setRest(exerciseId: ex, phase: .main, seconds: $0)) }), in: 0...300, step: 5) {
                Text(tf("отдых после: %@ с", s.restSec)).monospacedDigit()
            }.accessibilityIdentifier("pe-rest-\(ex)")
            HStack(spacing: 16) {
                Button(tr("Заменить")) { picking = .replace(ex) }.accessibilityIdentifier("pe-replace-\(ex)")
                Button(tr("Убрать"), role: .destructive) { go(.removeExercise(exerciseId: ex, phase: .main)) }.accessibilityIdentifier("pe-remove-\(ex)")
            }.buttonStyle(.borderless)
        }.padding(.vertical, 4)
    }
}
