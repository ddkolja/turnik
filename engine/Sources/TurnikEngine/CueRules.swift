/// Какой звуковой сигнал нужен в данный момент. Правила перенесены из PlayerClient.tsx (эффект отсчёта):
///  - перед самым первым стартом — словами «пять … один» (`num5` … `num1`), только если первой идёт основная часть:
///    заставка разминки длится 5 с, их занимает название, и счёт обрывал его на первой секунде;
///  - заставка основной части — тик в последние 3 с; вход в разминку/заминку — фраза;
///  - отдых — тик в последние 3 с;
///  - повторы с заложенным временем — тик за 10 с и в последние 5 с; упражнение на время — без сигналов.
public func cueName(phase: StepPhase, stepIndex: Int, plan: [PlanStep], remaining: Int, entering: Bool) -> String? {
    guard plan.indices.contains(stepIndex) else { return nil }
    let s = plan[stepIndex]
    switch phase {
    case .intro:
        if entering && s.phase == .warmup { return "warmup_start" }
        if entering && s.phase == .cooldown { return "cooldown_start" }
        if stepIndex == 0 && s.phase == .main && (1...5).contains(remaining) { return "num\(remaining)" }
        if s.phase == .main && (1...3).contains(remaining) { return "tick" }
    case .rest:
        if (1...3).contains(remaining) { return "tick" }
    case .exercise:
        if s.type == .reps && (remaining == 10 || (1...5).contains(remaining)) { return "tick" }
    default: break
    }
    return nil
}

/// Фраза в конце тренировки: пройдена целиком или остановлена раньше.
public func finishSound(finishedByPlan: Bool) -> String { finishedByPlan ? "great_work" : "stop" }

/// Длинный сигнал конца упражнения на время. Отметка рукой звука не даёт (T-30).
public func endSignal(finished: PlanStep, byHand: Bool) -> String? { !byHand && finished.type == .time ? "end" : nil }

/// Сигнал старта упражнения: разминка и заминка звучат мягче основной части.
public func startSignal(_ phase: PlanStep.Phase) -> String { phase == .main ? "go" : "tick" }

/// Что написать уведомлением о текущем шаге (для очков и часов).
public enum StepNote: Equatable, Sendable {
    case exercise(name: String, side: PlanStep.Side?, reps: Int?, seconds: Int?)
    case rest(seconds: Int)
}

public func stepNote(phase: StepPhase, stepIndex: Int, plan: [PlanStep]) -> StepNote? {
    guard plan.indices.contains(stepIndex) else { return nil }
    let s = plan[stepIndex]
    switch phase {
    case .exercise: return .exercise(name: s.name, side: s.side, reps: s.type == .reps ? s.reps : nil, seconds: s.type == .time ? s.duration : nil)
    case .rest: return s.restSec > 0 ? .rest(seconds: s.restSec) : nil
    default: return nil
    }
}
