import UserNotifications
import TurnikEngine

/// Упражнение в уведомлениях: короткая строка на каждый шаг, чтобы видеть её на очках и часах, не доставая телефон.
/// Включается в настройках тренировки. На паузе и после финиша уведомление снимается.
@MainActor
enum StepNotes {
    static let key = "stepNotes"
    private static let id = "turnik.step"
    private static var last = ""

    static func askPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
    }

    static func update(state: WorkoutState, plan: [PlanStep], workout: UUID?) {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: key), state.status == .running,
              let note = stepNote(phase: state.phase, stepIndex: state.stepIndex, plan: plan) else {
            if !last.isEmpty && (state.status != .running || state.phase == .intro) {
                center.removeDeliveredNotifications(withIdentifiers: [id]); last = ""
            }
            return
        }
        let step = "\(workout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)"
        guard step != last else { return }
        last = step
        let c = UNMutableNotificationContent()
        switch note {
        case .rest(let s): c.title = tr("Отдых") + " · " + tf("%@ с", s)
        case .exercise(let name, let side, let reps, let seconds):
            let sideText = side.map { " (" + ($0 == .left ? tr("левая") : tr("правая")) + ")" } ?? ""
            c.title = name + sideText + " · " + (reps.map { tf("%@ повт.", $0) } ?? tf("%@ с", seconds ?? 0))
        }
        c.interruptionLevel = .active
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }
}
