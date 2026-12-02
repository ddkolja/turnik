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
        let plan = [PlanStep(id: "a", name: "Подтягивания", type: .time, duration: 600, phase: .main),
                    PlanStep(id: "b", name: "Отжимания", type: .time, duration: 600, phase: .main)]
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
                switch m.state.status {
                case .idle: btn("Старт", "start") { m.act(.started) }
                case .running:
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
