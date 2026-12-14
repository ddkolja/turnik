import Foundation

// Автоматика шагов. Правила перенесены из PlayerClient.tsx (goToStep, restSecAfter, planSeconds и эффект таймера).
// Время здесь — «чистое»: секунды от старта без пауз. Переходы вычисляются по дедлайнам, а не по тикам,
// поэтому замороженное приложение сразу показывает верное состояние.

struct Timeline {
    var plan: [PlanStep]
    var options: RunOptions
    /// План и настройки до правок — для «вернуть как была».
    let original: [PlanStep]
    let originalOptions: RunOptions

    var phase: StepPhase = .none
    var step = 0
    var phaseStart: TimeInterval = 0
    var duration: TimeInterval?
    /// Подстроенное время по упражнению (адаптивный режим).
    var adaptive: [String: Int] = [:]
    /// Накопленные повторы по шагам с целью.
    var accum: [String: Int] = [:]
    /// Сколько повторов сделано или выставлено в последний раз (часть + упражнение + сторона): в следующем круге столько же.
    var done: [String: Int] = [:]
    /// Следующий вход в упражнение — повтор того же шага: без вступления.
    var repeating = false
    var results: [StepResult] = []
    /// По записи на каждый результат: номер шага плана и сколько повторов ушло в накопительную цель.
    var log: [(index: Int, accum: Int)] = []
    /// Записи, к которым вернулись «назад»: никуда не пропадают, ждут подтверждения или правки. Последняя — на экране.
    var ahead: [(result: StepResult, index: Int, accum: Int)] = []
    /// Все записанные подходы по порядку.
    var recorded: [StepResult] { results + ahead.reversed().map(\.result) }
    /// Подход, который сейчас перепроверяют.
    var revisit: StepResult? { phase == .exercise && ahead.last?.index == step ? ahead.last?.result : nil }
    var overrides: [Int: Int] = [:]
    var skippedCount = 0
    var byHand = false

    init(plan: [PlanStep], options: RunOptions) { self.plan = plan; self.options = options; self.original = plan; self.originalOptions = options }

    // MARK: правила

    static func introSeconds(_ p: PlanStep.Phase) -> Int { p == .main ? 10 : p == .cooldown ? 10 : 5 }

    func isPhaseStart(_ i: Int) -> Bool { i == 0 || plan[i].phase != plan[i - 1].phase }

    /// Время на упражнение: «на время» — заданное; повторы — выставленное руками или расчёт по сложности.
    func floorSeconds(_ s: PlanStep) -> Int {
        let d = s.difficulty ?? 3
        return d >= 5 ? 40 : d >= 4 ? 25 : 10
    }

    func calculatedSeconds(_ s: PlanStep) -> Int {
        let spr = (s.secPerRep ?? 0) > 0 ? s.secPerRep! : 3
        return max(floorSeconds(s), Int((Double(s.totalReps) * spr * options.difficultyFactor).rounded()))
    }

    func planSeconds(_ s: PlanStep) -> Int {
        if s.type == .time { return s.duration }
        if let p = s.planSec, p > 0 { return p }
        if options.adaptiveTime, !s.exerciseId.isEmpty, let a = adaptive[s.exerciseId] { return max(floorSeconds(s), a) }
        return calculatedSeconds(s)
    }

    /// Уходит ли упражнение само по истечении времени.
    func movesByItself(_ s: PlanStep) -> Bool {
        if s.countUp { return false }                         // бег ждёт нажатия
        if s.type == .time { return true }                    // «на время» — всегда
        return s.phase != .main || options.autoRest           // повторы: разминка/заминка сами, основная — по настройке
    }

    func restAfter(_ i: Int, spent: TimeInterval? = nil) -> Int {
        let cur = plan[i]
        // В разминке и заминке отдыха нет никакого; между сторонами — только заданный для сторон.
        if cur.phase != .main { return 0 }
        if cur.side == .left { return cur.restSec }
        let next = i + 1 < plan.count ? plan[i + 1] : nil
        let isCycleRest = next.map { cur.phase == .main && $0.phase == .main && $0.setIndex > cur.setIndex } ?? false
        var rest: Int
        if isCycleRest { rest = options.cycleRestOverride ?? cur.restSec }
        else if cur.restUser { rest = cur.restSec }
        else if cur.phase == .main, let o = options.restOverride { rest = o }
        else { rest = cur.restSec }
        if cur.phase == .main {
            if options.format == .emom, let sp = spent { rest = max(0, 60 - Int(sp) % 60) }
            if options.format == .tabata { rest = 10 }
        }
        // После основной части отдыха нет никогда: дальше заминка или конец.
        if cur.phase == .main && (next == nil || next!.phase != .main) { rest = 0 }
        return rest
    }

    /// Отдых между кругами впереди (по первой границе круга от текущего шага); nil — кругов впереди нет.
    func cycleRestAhead() -> Int? {
        let from = min(max(0, phase == .rest ? step : step), plan.count)
        for i in from..<max(from, plan.count - 1) where plan[i].phase == .main && plan[i + 1].phase == .main && plan[i + 1].setIndex > plan[i].setIndex {
            return restAfter(i)
        }
        return nil
    }

    /// Шаг с учётом повторов, выставленных руками, и того, сколько человек сделал в прошлом круге.
    func effective(_ i: Int) -> PlanStep {
        var s = plan[i]
        if let r = overrides[i] { s.reps = r }
        else if s.type == .reps, !s.exerciseId.isEmpty, let d = done[repsKey(s)], d > 0 { s.reps = d }
        return s
    }

    /// Плановое число входит в ключ: лесенку 10/20/30 правка одной ступени не переписывает.
    func repsKey(_ s: PlanStep) -> String { "\(s.phase.rawValue)|\(s.exerciseId)|\(s.side?.rawValue ?? "")|\(s.reps)" }

    /// Новое число повторов действует и дальше: прежние ручные значения того же упражнения впереди снимаются.
    mutating func remember(_ reps: Int, at i: Int) {
        let s = plan[i]
        guard s.type == .reps, !s.exerciseId.isEmpty, reps > 0 else { return }
        let k = repsKey(s)
        done[k] = reps
        for j in overrides.keys where j > i && plan.indices.contains(j) && repsKey(plan[j]) == k { overrides[j] = nil }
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
        step = i; phase = .exercise; phaseStart = t; repeating = false
        duration = movesByItself(plan[i]) ? TimeInterval(planSeconds(effective(i))) : nil
    }

    mutating func finishExercise(at t: TimeInterval, reps: Int? = nil) {
        let cur = effective(step)
        let spent = t - phaseStart
        // Подтверждают запись, к которой вернулись: время подхода прежнее, а не время правки.
        let old = revisit
        if old != nil { ahead.removeLast() } else { learn(cur, spent: spent) }
        let repsDone = cur.type == .reps ? ((reps ?? 0) > 0 ? reps! : old?.reps ?? cur.reps) : 0
        if cur.type == .reps, !ahead.contains(where: { repsKey(plan[$0.index]) == repsKey(plan[step]) }) { remember(repsDone, at: step) }
        results.append(StepResult(id: cur.id, name: cur.name, phase: cur.phase, reps: repsDone, seconds: old?.seconds ?? Int(spent.rounded()), round: cur.setIndex, endedAt: Int(t.rounded())))
        results[results.count - 1].sides = cur.sides
        var added = 0
        if let goal = cur.targetReps, goal > 0, cur.type == .reps {
            added = repsDone
            accum[cur.id, default: 0] += added
            repeating = accum[cur.id]! < goal
        } else {
            repeating = false
        }
        log.append((step, added))
        // Дальше ещё есть записанное — сразу к нему, без отдыха.
        if let next = ahead.last { revisitStep(next.index, at: t); return }
        let rest = restAfter(step, spent: spent)
        if rest > 0 && (step + 1 < plan.count || repeating) {
            phase = .rest; phaseStart = t; duration = TimeInterval(rest)
        } else if repeating {
            enterExercise(step, at: t)
        } else {
            enterStep(step + 1, at: t)
        }
    }

    /// Адаптивное время: фактические секунды + 2, не выше 2,5× расчётного. Невозможным замерам не верим.
    mutating func learn(_ s: PlanStep, spent: TimeInterval) {
        guard options.adaptiveTime, s.type == .reps, !s.exerciseId.isEmpty else { return }
        let took = Int(spent.rounded(.up)) + 2
        let plan = calculatedSeconds(s)
        guard took >= Int((Double(s.totalReps) * 0.7).rounded()) else { return }
        adaptive[s.exerciseId] = max(floorSeconds(s), min(Int((Double(plan) * 2.5).rounded()), took))
    }

    /// Применить все переходы по дедлайнам, наступившие к моменту `t`.
    mutating func advance(to t: TimeInterval) {
        while let d = duration, phaseStart + d <= t {
            let end = phaseStart + d
            byHand = false
            switch phase {
            case .intro: enterExercise(step, at: end)
            case .exercise: finishExercise(at: end)
            case .rest: if repeating { enterExercise(step, at: end) } else { enterStep(step + 1, at: end) }
            case .none, .done: return
            }
        }
    }

    /// Отметка «сделал»: только в упражнении.
    mutating func completeManually(at t: TimeInterval, reps: Int = 0) -> Bool {
        guard phase == .exercise else { return false }
        byHand = true
        finishExercise(at: t, reps: reps)
        return true
    }

    /// Пропуск ожидания: заставка → упражнение, отдых → следующий шаг (или повтор того же при накопительной цели).
    mutating func skipWait(at t: TimeInterval) {
        if phase == .intro || phase == .rest { byHand = true }
        switch phase {
        case .intro: enterExercise(step, at: t)
        case .rest: if repeating { enterExercise(step, at: t) } else { enterStep(step + 1, at: t) }
        default: break
        }
    }

    /// Подгонка длительности отдыха или упражнения с таймером. Остаток не опускается ниже секунды.
    mutating func adjustTime(by delta: Int, at t: TimeInterval) {
        guard phase == .rest || phase == .exercise, let d = duration else { return }
        let elapsed = t - phaseStart
        duration = max(elapsed + 1, d + TimeInterval(delta))
    }

    /// «Назад»: вернуться в записанный подход, чтобы поправить число. Запись остаётся, отсчёт стоит.
    mutating func goBack(at t: TimeInterval) -> Bool {
        guard phase == .intro || phase == .exercise || phase == .rest, let last = log.popLast() else { return false }
        byHand = true
        let r = results.removeLast()
        accum[r.id, default: 0] -= last.accum
        ahead.append((r, last.index, last.accum))
        revisitStep(last.index, at: t)
        return true
    }

    mutating func revisitStep(_ i: Int, at t: TimeInterval) {
        enterExercise(i, at: t)
        duration = nil
    }

    /// Перед правкой плана или удалением записи: всё записанное возвращается на место, тренировка — туда, откуда ушли.
    mutating func leaveRevisit(at t: TimeInterval) {
        guard !ahead.isEmpty else { return }
        var last = step
        while let a = ahead.popLast() {
            results.append(a.result); log.append((a.index, a.accum)); accum[a.result.id, default: 0] += a.accum
            last = a.index
        }
        enterStep(last + 1, at: t)
    }

    /// Правка повторов записанного подхода. Только для упражнений на повторы.
    mutating func editResult(_ i: Int, reps: Int) {
        let h = ahead.count - 1 - (i - results.count)   // запись, к которой вернулись «назад»
        if i >= results.count, ahead.indices.contains(h), reps > 0, plan[ahead[h].index].type == .reps {
            let o = ahead[h].result
            ahead[h].result = StepResult(id: o.id, name: o.name, phase: o.phase, reps: reps, seconds: o.seconds, skipped: o.skipped, round: o.round, endedAt: o.endedAt)
            ahead[h].result.sides = o.sides
            if ahead[h].accum > 0 { ahead[h].accum = reps }
            return
        }
        guard results.indices.contains(i), reps > 0, plan[log[i].index].type == .reps else { return }
        let o = results[i]
        results[i] = StepResult(id: o.id, name: o.name, phase: o.phase, reps: reps, seconds: o.seconds, skipped: o.skipped, round: o.round, endedAt: o.endedAt)
        results[i].sides = o.sides
        // Поправили последний подход упражнения — следующий круг берёт исправленное число.
        let k = repsKey(plan[log[i].index])
        if !log.dropFirst(i + 1).contains(where: { repsKey(plan[$0.index]) == k }) { remember(reps, at: log[i].index) }
        if log[i].accum > 0 || plan[log[i].index].targetReps != nil {
            accum[o.id, default: 0] += reps - log[i].accum
            log[i].accum = reps
        }
    }

    mutating func removeResult(_ i: Int) -> Bool {
        guard results.indices.contains(i) else { return false }
        let r = results.remove(at: i)
        accum[r.id, default: 0] -= log.remove(at: i).accum
        return true
    }

    /// Повторы шага впереди. Пройденные и несуществующие шаги, нулевые и нелепые числа — отвергаются.
    mutating func setPlannedReps(step i: Int, reps: Int) {
        let first = (phase == .rest && !repeating) ? step + 1 : step   // на отдыхе текущий шаг уже сделан
        guard plan.indices.contains(i), i >= first, plan[i].type == .reps, (1...999).contains(reps) else { return }
        overrides[i] = reps
        remember(reps, at: i)
    }

    func remaining(at t: TimeInterval) -> TimeInterval? {
        guard let d = duration else { return nil }
        return max(0, phaseStart + d - t)
    }
}
