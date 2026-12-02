import Foundation

/// Состояние = функция от плана, журнала и времени. Ни сети, ни UI, ни часов системы.
public func reduce(plan: [PlanStep], events: [Event], now: Date) -> WorkoutState {
    var state = WorkoutState()
    var seen = Set<UUID>()
    var startedAt: Date?
    var pausedAt: Date?
    var endAt: Date?   // момент, на котором время остановлено терминальным событием

    for e in events.sorted(by: { $0.seq < $1.seq }) {
        guard seen.insert(e.id).inserted else { continue }   // повтор — игнор
        state.lastSeq = max(state.lastSeq, e.seq)
        // Терминальность задана самой таблицей переходов: из finished/discarded/closed выходов нет
        // (кроме «Готово» на итоге).

        switch (e.kind, state.status) {
        case (.started, .idle):
            state.status = .running
            startedAt = e.at
        case (.paused, .running):
            state.status = .paused
            pausedAt = e.at
        case (.resumed, .paused):
            state.status = .running
            if let p = pausedAt { state.pausedTotal += e.at.timeIntervalSince(p) }
            pausedAt = nil
        case (.stepCompleted, .running):
            state.completedSteps += 1
            state.stepIndex = min(state.stepIndex + 1, plan.count)
        case (.finished, .running), (.finished, .paused):
            state.status = .finished
            endAt = e.at
        case (.discarded, .running), (.discarded, .paused):
            state.status = .discarded
            endAt = e.at
        case (.summaryDismissed, .finished):
            state.status = .closed
        default:
            break   // событие не к месту — не меняет состояние
        }
    }

    if let s = startedAt {
        let until = endAt ?? now
        var paused = state.pausedTotal
        if state.status == .paused, let p = pausedAt { paused += until.timeIntervalSince(p) }
        state.activeElapsed = max(0, until.timeIntervalSince(s) - paused)
        if state.status == .paused, let p = pausedAt { state.activeElapsed = max(0, p.timeIntervalSince(s) - state.pausedTotal) }
    }
    return state
}
