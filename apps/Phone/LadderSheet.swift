import SwiftUI
import TurnikEngine

/// Лесенка: правило «от, до, шаг, обратно» строит ступени, любую можно поправить, убрать или добавить руками.
/// Отдых один на все ступени.
struct LadderSheet: View {
    let name: String
    var isTime = false
    let start: [Int]
    let startRest: Int
    /// Сколько ступеней ещё поместится в тренировку.
    let limit: Int
    let onSave: ([Int], Int) -> Void
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?

    private struct Rung: Identifiable { let id = UUID(); var value: Int }
    @Environment(\.dismiss) private var dismiss
    @State private var rule = Ladder(from: 1, to: 10)
    @State private var rungs: [Rung] = []
    @State private var rest = 60

    private var top: Int { isTime ? 3600 : 1000 }
    private var unit: String { isTime ? tr("с") : "" }
    private var numbers: [Int] { rungs.map(\.value) }

    /// Поменяли правило — ступени строятся заново.
    private func part(_ key: WritableKeyPath<Ladder, Int>) -> Binding<Int> {
        Binding(get: { rule[keyPath: key] }, set: { rule[keyPath: key] = $0; build() })
    }
    private func build() { rungs = rule.reps.prefix(200).map { Rung(value: $0) } }
    private func after(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { f() } }

    var body: some View {
        let fits = !rungs.isEmpty && rungs.count <= limit
        NavigationStack {
            List {
                Section {
                    SecondsField(title: tr("От"), value: part(\.from), range: 1...top, step: isTime ? 5 : 1, unit: unit, live: true, id: "ladder-from")
                    SecondsField(title: tr("До"), value: part(\.to), range: 1...top, step: isTime ? 5 : 1, unit: unit, live: true, id: "ladder-to")
                    SecondsField(title: tr("Шаг"), value: part(\.step), range: 1...top, step: 1, unit: unit, live: true, id: "ladder-step")
                    Toggle(tr("И обратно"), isOn: Binding(get: { rule.back }, set: { rule.back = $0; build() })).tint(T.accent).accessibilityIdentifier("ladder-back")
                }
                Section {
                    SecondsField(title: tr("Отдых после каждой ступени"), value: $rest, live: true, id: "ladder-rest")
                }
                Section {
                    Text(numbers.prefix(60).map(String.init).joined(separator: ", ")).font(.headline).monospacedDigit().accessibilityIdentifier("ladder-preview")
                    ForEach(Array($rungs.enumerated()), id: \.element.id) { i, $r in
                        SecondsField(title: "\(i + 1)", value: $r.value, range: 1...top, step: isTime ? 5 : 1, unit: unit, live: true, id: "ladder-rung-\(i)")
                    }
                    .onDelete { rungs.remove(atOffsets: $0) }
                    .onMove { rungs.move(fromOffsets: $0, toOffset: $1) }
                    Button { rungs.append(Rung(value: numbers.last ?? 10)) } label: { Label(tr("Добавить ступень"), systemImage: "plus") }.accessibilityIdentifier("ladder-add")
                } header: { Text(tr("Ступени")) } footer: {
                    if rungs.count > limit { Text(tf("Слишком много ступеней: поместится %@", limit)).foregroundStyle(T.heart) }
                    else { Text(isTime ? tf("Всего секунд: %@", numbers.reduce(0, +)) : tf("Всего повторов: %@", numbers.reduce(0, +))) }
                }
                if onReplace != nil || onRemove != nil {
                    Section {
                        if let onReplace { Button(tr("Заменить это упражнение")) { dismiss(); after(onReplace) }.accessibilityIdentifier("ladder-replace") }
                        if let onRemove { Button(tr("Убрать из тренировки"), role: .destructive) { dismiss(); after(onRemove) }.accessibilityIdentifier("ladder-remove") }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg).scrollDismissesKeyboard(.immediately)
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() }.accessibilityIdentifier("ladder-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Сохранить")) { onSave(numbers, rest); dismiss() }.disabled(!fits).accessibilityIdentifier("ladder-save") }
            }
            .onAppear {
                guard rungs.isEmpty else { return }
                rest = startRest
                if start.count > 1 {
                    rungs = start.map { Rung(value: $0) }
                    rule = Ladder(start) ?? Ladder(from: start[0], to: start.max()!, step: max(1, abs(start[1] - start[0])))
                } else {   // новая лесенка
                    rule = isTime ? Ladder(from: 10, to: 60, step: 10, back: true) : Ladder(from: 1, to: 10, back: true)
                    build()
                }
            }
        }
    }
}

/// Числа по одному посреди занятия: ступени лесенки и подходы с разными числами. Сделанные сюда не входят.
struct RungsSheet: View {
    @ObservedObject var m: Model
    let exerciseId: String
    let name: String
    let onReplace: () -> Void
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss

    private func after(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { f() } }
    /// Идущая ступень правится на экране занятия.
    private var ahead: [Int] {
        let first = m.state.phase == .intro ? m.state.stepIndex : m.state.stepIndex + 1
        return m.plan.indices.filter { $0 >= first && m.plan[$0].phase == .main && m.plan[$0].exerciseId == exerciseId && m.plan[$0].side != .right }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(tr("Впереди")) {
                    ForEach(ahead, id: \.self) { i in
                        let s = m.plan[i], n = setMark(m.plan, at: i)?.number ?? 1
                        if s.type == .reps, !s.openReps {
                            SecondsField(title: "\(n)", value: Binding(get: { m.plan.indices.contains(i) ? m.plan[i].reps : s.reps }, set: { m.act(.plannedRepsSet(step: i, reps: $0)) }),
                                         range: 1...1000, step: 1, unit: "", id: "rung-\(i)")
                        } else { LabeledContent("\(n)", value: s.openReps ? tr("макс") : tf("%@ с", s.duration)) }
                    }
                }
                if let i = ahead.first {
                    Section {
                        SecondsField(title: tr("Отдых"), value: Binding(get: { m.plan.indices.contains(i) ? m.plan[i].restSec : 0 },
                                                                       set: { m.act(.planEdited(.setRest(exerciseId: exerciseId, phase: .main, seconds: $0))) }), id: "rung-rest")
                    }
                }
                Section {
                    Button(tr("Заменить это упражнение")) { dismiss(); after(onReplace) }.accessibilityIdentifier("ladder-replace")
                    Button(tr("Убрать из тренировки"), role: .destructive) { dismiss(); after(onRemove) }.accessibilityIdentifier("ladder-remove")
                }
            }
            .scrollContentBackground(.hidden).background(T.bg).scrollDismissesKeyboard(.immediately)
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("ladder-done") } }
        }
    }
}
