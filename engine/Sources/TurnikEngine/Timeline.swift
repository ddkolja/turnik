import Foundation

// Автоматика шагов. Правила перенесены из PlayerClient.tsx (goToStep, restSecAfter, planSeconds и эффект таймера).
// Время здесь — «чистое»: секунды от старта без пауз. Переходы вычисляются по дедлайнам, а не по тикам,
// поэтому замороженное приложение сразу показывает верное состояние.

struct Timeline {
    let plan: [PlanStep]
    let options: RunOptions

    var phase: StepPhase = .none
    var step = 0
    var phaseStart: TimeInterval = 0
    var duration: TimeInterval?

    init(plan: [PlanStep], options: RunOptions) { self.plan = plan; self.options = options }

    // MARK: правила

    static func introSeconds(_ p: PlanStep.Phase) -> Int { p == .main ? 15 : p == .cooldown ? 10 : 5 }

    func isPhaseStart(_ i: Int) -> Bool { i == 0 || plan[i].phase != plan[i - 1].phase }

    /// Время на упражнение: «на время» — заданное; повторы — выставленное руками или расчёт по сложности.
    func planSeconds(_ s: PlanStep) -> Int {
        if s.type == .time { return s.duration }
        if let p = s.planSec, p > 0 { return p }
        let d = s.difficulty ?? 3
        let floor = d >= 5 ? 40 : d >= 4 ? 25 : 10
        let spr = (s.secPerRep ?? 0) > 0 ? s.secPerRep! : 3
        return max(floor, Int((Double(s.reps) * spr * options.difficultyFactor).rounded()))
    }

    /// Уходит ли упражнение само по истечении времени.
    func movesByItself(_ s: PlanStep) -> Bool {
        if s.countUp { return false }                         // бег ждёт нажатия
        if s.type == .time { return true }                    // «на время» — всегда
        return s.phase != .main || options.autoRest           // повторы: разминка/заминка сами, основная — по настройке
    }

    func restAfter(_ i: Int) -> Int {
        let cur = plan[i]
        let next = i + 1 < plan.count ? plan[i + 1] : nil
        let isCycleRest = next.map { cur.phase == .main && $0.phase == .main && $0.setIndex > cur.setIndex } ?? false
        var rest: Int
        if isCycleRest { rest = options.cycleRestOverride ?? cur.restSec }
        else if cur.restUser { rest = cur.restSec }
        else if cur.phase == .main, let o = options.restOverride { rest = o }
        else { rest = cur.restSec }
        // После основной части отдыха нет никогда: дальше заминка или конец.
        if cur.phase == .main && (next == nil || next!.phase != .main) { rest = 0 }
        return rest
    }

    // MARK: переходы

    mutating func enterStep(_ i: Int, at t: TimeInterval) {
        step = i; phaseStart = t
        if i >= plan.count { phase = .done; duration = nil; step = plan.count; return }
        if isPhaseStart(i) {
            phase = .intro
            duration = TimeInterval(Self.introSeconds(plan[i].phase))
        } else {
            enterExercise(i, at: t)
        }
    }

    mutating func enterExercise(_ i: Int, at t: TimeInterval) {
        step = i; phase = .exercise; phaseStart = t
        duration = movesByItself(plan[i]) ? TimeInterval(planSeconds(plan[i])) : nil
    }

    mutating func finishExercise(at t: TimeInterval) {
        let rest = restAfter(step)
        if rest > 0 && step + 1 < plan.count {
            phase = .rest; phaseStart = t; duration = TimeInterval(rest)
        } else {
            enterStep(step + 1, at: t)
        }
    }

    /// Применить все переходы по дедлайнам, наступившие к моменту `t`.
    mutating func advance(to t: TimeInterval) {
        while let d = duration, phaseStart + d <= t {
            let end = phaseStart + d
            switch phase {
            case .intro: enterExercise(step, at: end)
            case .exercise: finishExercise(at: end)
            case .rest: enterStep(step + 1, at: end)
            case .none, .done: return
            }
        }
    }

    /// Отметка «сделал»: только в упражнении.
    mutating func completeManually(at t: TimeInterval) -> Bool {
        guard phase == .exercise else { return false }
        finishExercise(at: t)
        return true
    }

    func remaining(at t: TimeInterval) -> TimeInterval? {
        guard let d = duration else { return nil }
        return max(0, phaseStart + d - t)
    }
}
