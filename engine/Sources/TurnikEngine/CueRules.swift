/// Какой звуковой сигнал нужен в данный момент. Правила перенесены из PlayerClient.tsx (эффект отсчёта):
///  - перед самым первым стартом — словами «пять … один» (`num5` … `num1`);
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
        if stepIndex == 0 && (1...5).contains(remaining) { return "num\(remaining)" }
        if s.phase == .main && (1...3).contains(remaining) { return "tick" }
    case .rest:
        if (1...3).contains(remaining) { return "tick" }
    case .exercise:
        if s.type == .reps && (remaining == 10 || (1...5).contains(remaining)) { return "tick" }
    default: break
    }
    return nil
}
