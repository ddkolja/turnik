import SwiftUI
import TurnikEngine

/// Другая разминка или заминка прямо во время тренировки. Разминку можно сменить, пока она идёт, заминку — в любой момент.
struct RoutineSwapSheet: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var card: CardData?
    @State private var error = ""
    @State private var loading = ""

    private var inWarmup: Bool {
        m.plan.indices.contains(m.state.stepIndex) && m.plan[m.state.stepIndex].phase == .warmup
    }

    var body: some View {
        NavigationStack {
            List {
                if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("swap-error") }
                if let c = card {
                    if inWarmup { section(tr("Разминка"), .warmup, c.warmup.options) }
                    section(tr("Заминка"), .cooldown, c.cooldown.options)
                } else if error.isEmpty {
                    ProgressView()
                }
            }
            .navigationTitle(tr("Разминка и заминка")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() }.accessibilityIdentifier("swap-cancel") } }
        }
        .task {
            guard let id = m.planInput?.workoutId else { error = tr("У этой тренировки нет наборов"); return }
            do { card = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: id)) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func section(_ title: String, _ phase: PlanStep.Phase, _ options: [CardOption]) -> some View {
        Section(title) {
            if m.plan.indices.contains(m.state.stepIndex), m.plan[m.state.stepIndex...].contains(where: { $0.phase == phase }) {
                Button(phase == .warmup ? tr("Без разминки") : tr("Без заминки")) { m.act(.planEdited(.removePhase(phase))); dismiss() }
                    .disabled(!loading.isEmpty).accessibilityIdentifier("swap-\(phase.rawValue)-none")
            }
            ForEach(options) { o in
                Button { Task { await pick(o, phase) } } label: {
                    HStack {
                        Text(o.name).foregroundStyle(.primary)
                        Spacer()
                        if loading == o.id + phase.rawValue { ProgressView() }
                        else { Text(tf("%@ мин", max(1, (o.totalSec + 30) / 60))).foregroundStyle(.secondary) }
                    }
                }.disabled(!loading.isEmpty).accessibilityIdentifier("swap-\(phase.rawValue)-\(o.id)")
            }
        }
    }

    private func pick(_ o: CardOption, _ phase: PlanStep.Phase) async {
        guard let id = m.planInput?.workoutId else { return }
        loading = o.id + phase.rawValue; defer { loading = "" }
        do {
            let d = try await API.shared.startPlanData(id: id, warmup: phase == .warmup ? o.id : "none", cooldown: phase == .cooldown ? o.id : "none")
            let input = try JSONDecoder().decode(PlanInput.self, from: d)
            let items = phase == .warmup ? input.warmupItems : input.cooldownItems
            guard !items.isEmpty else { error = tr("В этом наборе нет упражнений"); return }
            m.act(.planEdited(.setRoutine(phase: phase, items: items)))
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
