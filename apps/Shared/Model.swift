import SwiftUI
import TurnikEngine

/// Сеанс HealthKit. Пока — флаг, чтобы видеть правило И-1; настоящий HKWorkoutSession подключается следующим шагом.
class HealthFlag: NSObject, HealthControl {
    var alive = false
    /// Запустить настоящий сеанс (часы — основной, телефон — зеркальный). Базовый — только флаг.
    func start() {}
    var lastEnd: String = "—"
    var closedWorkout: UUID?
    /// Настоящее состояние HKWorkoutSession (для проверки в эмуляторе и на устройстве).
    var real = "нет"
    var current: () -> UUID? = { nil }
    var isAlive: Bool { alive }
    func end(save: Bool) { alive = false; closedWorkout = current(); lastEnd = save ? "закрыт с записью" : "закрыт без записи" }
}

@MainActor
final class Model: ObservableObject {
    @Published var state = WorkoutState()
    @Published var healthText = "нет"
    let session: Session
    let link = Link()
    let health: HealthFlag = PlatformHealth()
    private var timer: Timer?

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let plan = Model.samplePlan()
        // Одна тренировка на оба устройства: id фиксирован, пока нет плана с сервера.
        let journal = try! Journal(url: dir.appendingPathComponent("journal.jsonl"))
        session = Session(plan: plan, journal: journal)
        health.current = { [session] in session.currentWorkout }
        session.transport = link
        session.health = health
        link.onMessage = { [weak self] m in Task { @MainActor in try? self?.session.receive(m); self?.refresh() } }
        link.onActivated = { [weak self] in Task { @MainActor in
            guard let s = self else { return }
            s.link.send(.snapshot(s.session.snapshot)); try? s.session.settle(); s.refresh() } }
        link.start()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
    }

    /// Пока плана с сервера нет — настоящая сборка `buildPlan` из тестового набора (разминка со Skin the Cat, основная, стороны).
    static func samplePlan() -> [PlanStep] {
        func ex(_ id: String, _ ru: String, _ en: String, type: String, reps: Int? = nil, dur: Int? = nil, side: Bool = false) -> PlanItem {
            PlanItem(id: id, reps: reps, durationSec: dur, restSec: 60, sets: 3,
                     exercise: ExerciseSpec(id: id, nameRu: ru, nameEn: en, exerciseType: type, defaultReps: reps,
                                            defaultDurationSec: dur, perSide: side, sideMode: side ? "EACH" : nil))
        }
        var warm = ex("w1", "Skin the Cat", "Skin the Cat", type: "REPS", reps: 1); warm.sets = 1
        return buildPlan(PlanInput(
            main: [ex("m1", "Подтягивания", "Pull-ups", type: "REPS", reps: 8),
                   ex("m2", "Отжимания", "Push-ups", type: "REPS", reps: 15),
                   ex("m3", "Планка сбоку", "Side plank", type: "TIME", dur: 30, side: true)],
            cycles: 1, cycleRestSec: 60, restBetweenExerciseSec: 60, warmupItems: [warm]))
    }

    var stepTitle: String { state.stepIndex < session.plan.count ? session.plan[state.stepIndex].name : "—" }

    func refresh() {
        state = session.state()
        // Часы — основное устройство: сеанс Health стартует у них при любом running/paused (в т.ч. по команде с телефона).
        #if os(watchOS)
        if state.needsHealthSession && !health.alive && health.closedWorkout != session.currentWorkout { health.alive = true; health.start() }
        #endif
        healthText = (health.alive ? "жив" : health.lastEnd) + " · HK: " + health.real
    }

    func act(_ k: EventKind) {
        #if os(iOS)
        // На телефоне своего сеанса нет, пока часы не подключены: он зеркальный.
        #endif
        try? session.perform(k)
        if k == .started { health.alive = true; health.lastEnd = "—"; health.start() }
        refresh()
    }

}

struct WorkoutView: View {
    @StateObject private var m = Model()
    let title: String
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(title).font(.caption)
                Text(label(m.state.status)).font(.headline).accessibilityIdentifier("status")
                Text("сеанс Health: \(m.healthText)").font(.caption2).accessibilityIdentifier("health")
                if m.state.status == .running || m.state.status == .paused {
                    Text(m.stepTitle).font(.title3).accessibilityIdentifier("step")
                    Text("\(m.state.completedSteps + 1) из \(m.session.plan.count)").font(.caption2).accessibilityIdentifier("progress")
                }
                if m.state.status == .finished {
                    let sm = m.state.summary
                    Text("Время \(Int(sm.duration) / 60):\(String(format: "%02d", Int(sm.duration) % 60))").font(.title3)
                        .accessibilityIdentifier("summary-duration")
                    ForEach(Array(sm.main.enumerated()), id: \.offset) { _, r in
                        Text(r.reps > 0 ? "\(r.name) — \(r.reps)" : "\(r.name) — \(r.seconds) с").font(.caption)
                    }.accessibilityIdentifier("summary-list")
                }
                switch m.state.status {
                case .idle: btn("Старт", "start") { m.act(.started) }
                case .running:
                    btn("Готово — дальше", "next") { m.act(.stepCompleted(reps: 0)) }
                    btn("Пауза", "pause") { m.act(.paused) }
                    btn("Завершить", "finish") { m.act(.finished) }
                    btn("Выйти без сохранения", "discard") { m.act(.discarded) }
                case .paused:
                    btn("Продолжить", "resume") { m.act(.resumed) }
                    btn("Завершить", "finish") { m.act(.finished) }
                    btn("Выйти без сохранения", "discard") { m.act(.discarded) }
                case .finished: btn("Готово", "done") { m.act(.summaryDismissed) }
                case .discarded, .closed: btn("Новая", "new") { m.act(.started) }
                }
            }.padding()
        }
    }
    func btn(_ t: String, _ id: String, _ a: @escaping () -> Void) -> some View {
        Button(t, action: a).buttonStyle(.borderedProminent).accessibilityIdentifier(id)
    }
    func label(_ s: Status) -> String {
        switch s { case .idle: "Не начата"; case .running: "Идёт"; case .paused: "ПАУЗА"
        case .finished: "Итог"; case .discarded: "Выход без записи"; case .closed: "Закрыта" }
    }
}
