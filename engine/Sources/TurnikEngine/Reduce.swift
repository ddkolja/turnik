import Foundation

/// Состояние = функция от плана, журнала и времени. Ни сети, ни UI, ни часов системы.
public func reduce(plan: [PlanStep], events: [Event], now: Date, options: RunOptions = RunOptions()) -> WorkoutState {
    var state = WorkoutState()
    var seen = Set<UUID>()
    var startedAt: Date?
    var pausedAt: Date?
    var endAt: Date?        // момент, на котором время остановлено терминальным событием
    var tl = Timeline(plan: plan, options: options)

    /// «Чистое» время на момент `d`: без накопленных пауз.
    func active(_ d: Date) -> TimeInterval {
        guard let s = startedAt else { return 0 }
        return max(0, d.timeIntervalSince(s) - state.pausedTotal)
    }

    /// Время события для правок: на паузе часы стоят на моменте паузы.
    func clock(_ d: Date) -> TimeInterval { state.status == .paused ? (pausedAt.map(active) ?? active(d)) : active(d) }

    for e in events.sorted(by: { ($0.seq, $0.at) < ($1.seq, $1.at) }) {
        guard seen.insert(e.id).inserted else { continue }   // повтор — игнор
        state.lastSeq = max(state.lastSeq, e.seq)
        if state.status == .running { tl.advance(to: active(e.at)) }

        // Терминальность задана самой таблицей переходов: из finished/discarded/closed выходов нет
        // (кроме «Готово» на итоге).
        switch (e.kind, state.status) {
        case (.started, .idle):
            state.status = .running
            startedAt = e.at
            tl.enterStep(0, at: 0)
        case (.paused, .running):
            if tl.idleSuspected(elapsed: active(e.at) - tl.phaseStart) { tl.idleCleared = true }
            state.status = .paused
            pausedAt = e.at
        case (.resumed, .paused):
            state.status = .running
            if let p = pausedAt { state.pausedTotal += e.at.timeIntervalSince(p) }
            pausedAt = nil
        case (.stepCompleted(let reps), .running):
            let again = tl.revisit != nil
            if tl.completeManually(at: active(e.at), reps: reps), !again { state.completedSteps += 1 }
        case (.phaseSkipped, .running):
            tl.skipWait(at: active(e.at))
        case (.timeAdjusted(let d), .running):
            tl.adjustTime(by: d, at: active(e.at))
        case (.stepBack, .running), (.stepBack, .paused):
            _ = tl.goBack(at: clock(e.at))
        case (.restarted, .running), (.restarted, .paused):
            if tl.restartRevisit(at: clock(e.at)) { state.completedSteps = max(0, state.completedSteps - 1) }
        case (.resultEdited(let i, let reps), .running), (.resultEdited(let i, let reps), .paused):
            tl.editResult(i, reps: reps)
            tl.syncSum(at: clock(e.at))
        case (.sideRepsSet(let i, let l, let r), .running), (.sideRepsSet(let i, let l, let r), .paused):
            tl.setSides(i, left: l, right: r)
        case (.resultRemoved(let i), .running), (.resultRemoved(let i), .paused):
            tl.leaveRevisit(at: clock(e.at))
            let from = tl.log.indices.contains(i) ? tl.log[i].index : nil
            if tl.removeResult(i) {
                state.completedSteps = max(0, state.completedSteps - 1)
                if let from { tl.reopenVolume(from, at: clock(e.at)) }
            }
            tl.syncSum(at: clock(e.at))
        case (.plannedRepsSet(let i, let reps), .running), (.plannedRepsSet(let i, let reps), .paused):
            tl.setPlannedReps(step: i, reps: reps)
        case (.planEdited(.setWeight(let ex, let kg)), .running), (.planEdited(.setWeight(let ex, let kg)), .paused):
            tl.setWeight(ex, kg: kg)   // вес не трогает план: возврат к записанному подходу остаётся
        case (.planEdited(let edit), .running), (.planEdited(let edit), .paused):
            tl.leaveRevisit(at: clock(e.at))
            tl.apply(edit, at: clock(e.at))
        case (.skipped(let reps), .running):
            tl.skip(at: active(e.at), reps: reps)
        case (.finished, .running), (.finished, .paused):
            state.status = .finished
            endAt = e.at
            state.finishedByPlan = tl.phase == .done
        case (.discarded, .running), (.discarded, .paused):
            state.status = .discarded
            endAt = e.at
        case (.summaryDismissed, .finished):
            state.status = .closed
        case (.reopened, .finished), (.reopened, .closed):
            // План пройден до конца — продолжать нечего.
            guard !state.finishedByPlan else { break }
            state.status = .paused
            if pausedAt == nil { pausedAt = endAt }
            endAt = nil
            state.reopened += 1
        default:
            break   // событие не к месту — не меняет состояние
        }
    }

    if let s = startedAt {
        let until = endAt ?? now
        var paused = state.pausedTotal
        // Закончили прямо с паузы: стояние на паузе в длительность не идёт.
        if let p = pausedAt { paused += max(0, until.timeIntervalSince(p)) }
        state.activeElapsed = max(0, until.timeIntervalSince(s) - paused)
        if state.status == .paused, let p = pausedAt { state.activeElapsed = max(0, p.timeIntervalSince(s) - state.pausedTotal) }
    }

    state.results = tl.recorded
    switch state.status {
    case .running:
        tl.advance(to: active(now))
        state.phase = tl.phase; state.stepIndex = tl.step
        state.phaseRemaining = tl.remaining(at: active(now))
        state.phaseElapsed = tl.phase == .done ? 0 : max(0, active(now) - tl.phaseStart)
        state.phaseAllowance = tl.allowance
        state.secondsLeft = tl.secondsLeft(at: active(now))
        state.idleSuspected = tl.idleSuspected(elapsed: state.phaseElapsed)
        // План кончился: время стоит на конце последнего шага, а не бежит, пока приложение спало.
        if tl.phase == .done, let s = startedAt {
            state.activeElapsed = tl.phaseStart
            state.planEndedAt = s.addingTimeInterval(tl.phaseStart + state.pausedTotal)
        }
    case .paused:
        let t = pausedAt.map(active) ?? active(now)
        state.phase = tl.phase; state.stepIndex = tl.step
        state.phaseRemaining = tl.remaining(at: t)
        state.phaseElapsed = max(0, t - tl.phaseStart)
        state.phaseAllowance = tl.allowance
        state.secondsLeft = tl.secondsLeft(at: t)
        state.idleSuspected = tl.idleSuspected(elapsed: state.phaseElapsed)
    default:
        state.phase = .none; state.phaseRemaining = nil
        state.stepIndex = tl.step
    }
    // Всё, что зависит от прошедших шагов, берём после перехода по таймерам.
    state.repeatsStep = tl.repeating
    state.results = tl.recorded
    state.learnedPace = tl.learned
    // План отдаём с учётом повторов, выставленных руками и сделанных в прошлых кругах:
    // во втором круге упражнение уже стоит с тем числом, которое человек реально сделал.
    state.plan = tl.plan.indices.map { tl.effective($0) }
    state.restAll = tl.options.restOverride
    state.cycleRestAll = tl.options.cycleRestOverride
    state.cycleRestNow = tl.cycleRestAhead()
    state.skippedCount = tl.skippedCount
    state.repsOverrides = tl.overrides
    state.weights = tl.weights
    state.targetDone = tl.plan.indices.contains(tl.step) ? (tl.accum[tl.plan[tl.step].id] ?? 0) : 0
    state.byHand = tl.byHand
    state.revisit = tl.revisit
    state.revisitIndex = tl.revisit == nil ? nil : tl.results.count
    return state
}
