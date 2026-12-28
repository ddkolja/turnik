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
    /// Отсчёт текущего подхода, подогнанный «±» там, где переход по нему выключен (`duration` нет).
    var manualAllowance: Int?
    /// Выученный темп по упражнениям (адаптивный режим): начинается с того, что запомнили прошлые занятия.
    var learned: [String: LearnedPace] = [:]
    /// На этом упражнении уже ставили паузу после долгого ожидания: подозрение не повторяем, темп не учим.
    var idleCleared = false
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
    /// Вес снаряда по упражнениям, кг.
    var weights: [String: Double] = [:]
    /// Длина отдыха, которую поправили во время отдыха: действует на следующие отдыхи того же упражнения.
    var restMemory: [String: Int] = [:]
    var skippedCount = 0
    var byHand = false
    /// Отдых между сторонами, переключённый по ходу: переживает «вернуть как была».
    var sideRestNow: Int?

    init(plan: [PlanStep], options: RunOptions) { self.plan = plan; self.options = options; self.original = plan; self.originalOptions = options; self.learned = options.pace.learned }

    // MARK: правила

    static func introSeconds(_ p: PlanStep.Phase) -> Int { p == .main ? 10 : p == .cooldown ? 10 : 5 }

    func isPhaseStart(_ i: Int) -> Bool { i == 0 || plan[i].phase != plan[i - 1].phase }

    /// Время на упражнение: «на время» — заданное; повторы — выставленное руками или расчёт по сложности.
    func floorSeconds(_ s: PlanStep) -> Int {
        let d = s.difficulty ?? 3
        return d >= 5 ? 40 : d >= 4 ? 25 : 10
    }

    /// Подход к снаряду или вставание в упор: добавляется к каждому подходу на повторы всегда (слова владельца 17.12.2026).
    static let leadInSeconds = 5

    /// Секунд на один повтор: своё значение упражнения главнее; иначе по сложности упражнения.
    /// Опора — владелец: 8 выходов силой (сложность 5) занимают около минуты; до сложности 3 прежние 3 секунды.
    static func secondsPerRep(difficulty: Int?) -> Double {
        switch difficulty ?? 3 { case ...3: return 3; case 4: return 4.5; default: return 7.5 }
    }

    func calculatedSeconds(_ s: PlanStep) -> Int {
        let work = Int((Double(s.totalReps) * baseRate(s) * options.difficultyFactor * options.pace.factor).rounded())
        return max(floorSeconds(s), work + Self.leadInSeconds)
    }

    /// Расчётный темп без запомненного: своё значение упражнения или по сложности.
    func baseRate(_ s: PlanStep) -> Double { (s.secPerRep ?? 0) > 0 ? s.secPerRep! : Self.secondsPerRep(difficulty: s.difficulty) }

    func planSeconds(_ s: PlanStep) -> Int {
        if s.type == .time { return s.duration }
        if let p = s.planSec, p > 0 { return p }
        if options.adaptiveTime, !s.exerciseId.isEmpty, let l = learned[s.exerciseId] {
            return max(floorSeconds(s), Int((Double(s.totalReps) * l.secPerRep).rounded()) + Self.leadInSeconds)
        }
        return calculatedSeconds(s)
    }

    /// Время текущего упражнения в секундах, если оно известно (даже когда переход по таймеру выключен).
    var allowance: Int? {
        guard phase == .exercise, plan.indices.contains(step), !plan[step].countUp,
              !(plan[step].bySets && plan[step].type == .reps) else { return nil }
        return manualAllowance ?? planSeconds(effective(step))
    }

    /// Уходит ли упражнение само по истечении времени.
    func movesByItself(_ s: PlanStep) -> Bool {
        if s.countUp { return false }                         // бег ждёт нажатия
        if s.bySets && s.type == .reps { return false }        // объём набирают сколько угодно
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
        else if cur.phase == .main, let m = restMemory[cur.exerciseId] { rest = m }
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

    /// «По подходам»: упражнение уже закрыто (объём набран, пропущено или подход на время записан).
    /// Впереди такое бывает, только когда вернулись добирать удалённую запись.
    func setsClosed(_ i: Int) -> Bool {
        guard plan.indices.contains(i), plan[i].bySets, plan[i].phase == .main else { return false }
        let mine = log.indices.filter { log[$0].index == i }
        guard plan[i].type == .reps, let goal = plan[i].targetReps else { return !mine.isEmpty }
        return (accum[plan[i].id] ?? 0) >= goal || mine.contains { results[$0].skipped }
    }

    /// «По подходам»: удалили запись упражнения, с которого уже ушли, — возвращаемся добирать его объём.
    mutating func reopenVolume(_ i: Int, at t: TimeInterval) {
        guard i < step, plan.indices.contains(step), plan[step].phase == .main, phase != .intro,
              plan[i].bySets, plan[i].phase == .main, plan[i].type == .reps, !setsClosed(i) else { return }
        step = i; phase = .rest; phaseStart = t; duration = nil; repeating = true; idleCleared = false
    }

    mutating func enterStep(_ first: Int, at t: TimeInterval) {
        var i = first
        while setsClosed(i) { i += 1 }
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
        step = i; phase = .exercise; phaseStart = t; repeating = false; idleCleared = false; manualAllowance = nil
        duration = movesByItself(plan[i]) ? TimeInterval(planSeconds(effective(i))) : nil
    }

    mutating func finishExercise(at t: TimeInterval, reps: Int? = nil) {
        let cur = effective(step)
        let spent = t - phaseStart
        // Подтверждают запись, к которой вернулись: время подхода прежнее, а не время правки.
        let old = revisit
        if old != nil { ahead.removeLast() } else { learn(cur, spent: spent) }
        let repsDone = cur.type == .reps ? ((reps ?? 0) > 0 ? reps! : old?.reps ?? cur.reps) : 0
        if cur.type == .reps, !cur.bySets, !ahead.contains(where: { repsKey(plan[$0.index]) == repsKey(plan[step]) }) { remember(repsDone, at: step) }
        results.append(StepResult(id: cur.id, name: cur.name, phase: cur.phase, reps: repsDone, seconds: old?.seconds ?? Int(spent.rounded()), round: cur.setIndex, endedAt: Int(t.rounded())))
        results[results.count - 1].sides = cur.sides
        results[results.count - 1].weightKg = old != nil ? old!.weightKg : weights[cur.weightKey]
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
        // Между сторонами отдыха по нажатию нет: только заданный для сторон, как в круговой.
        if cur.bySets && cur.phase == .main && cur.side != .left { enterSetsRest(at: t); return }
        let rest = restAfter(step, spent: spent)
        if rest > 0 && (step + 1 < plan.count || repeating) {
            phase = .rest; phaseStart = t; duration = TimeInterval(rest)
        } else if repeating {
            enterExercise(step, at: t)
        } else {
            enterStep(step + 1, at: t)
        }
    }

    /// «По подходам»: после порции всегда отдых без таймера; дальше — только нажатием. После всей основной части его нет.
    mutating func enterSetsRest(at t: TimeInterval) {
        if repeating || (step + 1 < plan.count && plan[step + 1].phase == .main) {
            phase = .rest; phaseStart = t; duration = nil; idleCleared = false
        } else {
            enterStep(step + 1, at: t)
        }
    }

    /// «По подходам»: объём или записи поправили — решить заново, закончено ли текущее упражнение.
    mutating func syncSetsVolume(at t: TimeInterval) {
        guard ahead.isEmpty, plan.indices.contains(step) else { return }
        let s = plan[step]
        guard s.bySets, s.phase == .main, s.type == .reps, let goal = s.targetReps else { return }
        let reached = (accum[s.id] ?? 0) >= goal
        switch phase {
        case .rest:
            repeating = !reached
            // После всей основной части отдыха нет.
            if reached && !(step + 1 < plan.count && plan[step + 1].phase == .main) { enterStep(step + 1, at: t) }
        case .exercise where reached: enterStep(step + 1, at: t)
        default: break
        }
    }

    /// Запомнить темп: секунды на повтор без подхода к снаряду. Замер быстрее 0,7 с на повтор — невозможный, не берём;
    /// медленнее 2,5× расчётного — обрезаем (человек отвлёкся).
    mutating func learn(_ s: PlanStep, spent: TimeInterval) {
        guard options.adaptiveTime, !s.bySets, s.type == .reps, !s.exerciseId.isEmpty, s.totalReps > 0, !idleCleared else { return }
        let sample = (spent - Double(Self.leadInSeconds)) / Double(s.totalReps)
        guard sample >= 0.7 else { return }
        let cap = baseRate(s) * options.difficultyFactor * options.pace.factor * 2.5
        var l = learned[s.exerciseId] ?? LearnedPace(secPerRep: 0, samples: 0)
        l.add(min(sample, cap))
        learned[s.exerciseId] = l
    }

    /// Сколько можно не нажимать, прежде чем считать, что человек отвлёкся (владелец, 23.12.2026: 3 минуты).
    /// Включена ли сама автопауза — настройка приложения.
    static let idleLimit: TimeInterval = 180

    /// Длинный подход (100 повторов — около пяти минут) сам по себе не простой: ему даётся полтора расчётных времени.
    /// «По подходам» — всегда три минуты от последнего нажатия.
    var idleAfter: TimeInterval {
        guard plan.indices.contains(step), phase == .exercise, plan[step].type == .reps, !plan[step].bySets else { return Self.idleLimit }
        return max(Self.idleLimit, Double(max(planSeconds(effective(step)), manualAllowance ?? 0)) * 1.5)
    }

    func idleSuspected(elapsed: TimeInterval) -> Bool {
        guard !idleCleared, plan.indices.contains(step), !plan[step].countUp, elapsed > idleAfter else { return false }
        let s = plan[step]
        // По подходам — от последнего нажатия: и на подходе, и на отдыхе без таймера.
        if s.bySets && s.phase == .main { return (phase == .exercise && !movesByItself(s)) || (phase == .rest && duration == nil) }
        return phase == .exercise && !movesByItself(s) && s.type == .reps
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
        let elapsed = t - phaseStart
        guard phase == .rest || phase == .exercise, let d = duration else {
            // Подход без автоперехода: меняется только показанный отсчёт. Вышло время — добавка считается от нажатия.
            if let a = allowance, delta > 0 || Int(elapsed) < a { manualAllowance = max(Int(elapsed) + 1, max(a, Int(elapsed)) + delta) }
            return
        }
        duration = max(elapsed + 1, d + TimeInterval(delta))
        if phase == .rest, plan.indices.contains(step), !plan[step].exerciseId.isEmpty { restMemory[plan[step].exerciseId] = Int((duration ?? 0).rounded()) }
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

    /// «Заново»: записанный подход, к которому вернулись, снимается, и упражнение идёт с начала (отсчёт — с полного времени).
    mutating func restartRevisit(at t: TimeInterval) -> Bool {
        guard revisit != nil else { return false }
        ahead.removeLast()
        byHand = true
        enterExercise(step, at: t)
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
            ahead[h].result.weightKg = o.weightKg
            if ahead[h].accum > 0 { ahead[h].accum = reps }
            return
        }
        guard results.indices.contains(i), reps > 0, plan[log[i].index].type == .reps else { return }
        let o = results[i]
        results[i] = StepResult(id: o.id, name: o.name, phase: o.phase, reps: reps, seconds: o.seconds, skipped: o.skipped, round: o.round, endedAt: o.endedAt)
        results[i].sides = o.sides
        results[i].weightKg = o.weightKg
        // Поправили последний подход упражнения — следующий круг берёт исправленное число.
        let k = repsKey(plan[log[i].index])
        if !log.dropFirst(i + 1).contains(where: { repsKey(plan[$0.index]) == k }) { remember(reps, at: log[i].index) }
        if log[i].accum > 0 || plan[log[i].index].targetReps != nil {
            accum[o.id, default: 0] += reps - log[i].accum
            log[i].accum = reps
        }
    }

    /// Левая и правая по-разному. Следующий круг берёт левую, разницу сторон показывает экран.
    mutating func setSides(_ i: Int, left: Int, right: Int) {
        guard left > 0, right > 0 else { return }
        let h = ahead.count - 1 - (i - results.count)
        let onAhead = i >= results.count && ahead.indices.contains(h)
        guard onAhead ? ahead[h].result.sides == 2 : results.indices.contains(i) && results[i].sides == 2 else { return }
        editResult(i, reps: left)
        let other = left == right ? nil : right
        if onAhead { ahead[h].result.right = other } else { results[i].right = other }
    }

    /// Вес снаряда. Вернулись к записанному подходу — меняется только его вес.
    mutating func setWeight(_ key: String, kg: Double) {
        guard !key.isEmpty, (0...500).contains(kg) else { return }
        if revisit != nil, plan[step].weightKey == key { ahead[ahead.count - 1].result.weightKg = kg; return }
        weights[key] = kg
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
        guard plan.indices.contains(i), i >= first, plan[i].type == .reps, (1...Self.maxReps).contains(reps) else { return }
        overrides[i] = reps
        remember(reps, at: i)
    }

    func remaining(at t: TimeInterval) -> TimeInterval? {
        guard let d = duration else { return nil }
        return max(0, phaseStart + d - t)
    }
}
