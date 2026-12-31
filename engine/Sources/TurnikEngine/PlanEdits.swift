import Foundation

// Правки оставшейся части тренировки. Перенос из PlayerClient.tsx: deleteExercise, removePhase, removeExerciseById,
// setRestFor, changeGlobalRest, swapPlan, movePlan, setRepsFor, setDurationFor, setSetsFor, addRound, setTotalRounds,
// replaceExercise, addExercise, skip. Правим строго то, что впереди: уже сделанное не возвращается в очередь.

extension Timeline {
    /// Первый шаг, который ещё предстоит: на отдыхе текущий уже сделан (кроме повтора того же шага).
    var editFrom: Int {
        switch phase {
        case .rest: return repeating ? step : min(step + 1, plan.count)
        default: return min(step, plan.count)
        }
    }

    private func ahead(_ i: Int, _ ex: String, _ ph: PlanStep.Phase) -> Bool {
        i >= editFrom && plan[i].exerciseId == ex && plan[i].phase == ph
    }

    /// После структурной правки номера шагов поплыли: повторы, выставленные руками по номеру, сбрасываем.
    private mutating func dropOverridesAhead() { let f = editFrom; overrides = overrides.filter { $0.key < f } }

    private func standingOn(_ ex: String, _ ph: PlanStep.Phase) -> Bool {
        (phase == .exercise || phase == .intro) && plan.indices.contains(step) && plan[step].exerciseId == ex && plan[step].phase == ph
    }

    /// Стоим на месте, которое правка затронула: показываем то, что теперь здесь.
    private mutating func reenter(at t: TimeInterval, exercise: Bool) {
        if step >= plan.count { phase = .done; duration = nil; step = plan.count; return }
        exercise ? enterExercise(step, at: t) : enterStep(step, at: t)
    }

    /// Предел отдыха, который можно поставить руками: час.
    static let maxRest = 3600
    /// Предел повторов и общего объёма: «1000 за день» — обычное дело.
    static let maxReps = 10000

    /// Идущий отдых пересчитывается по новым правилам, прошедшее время остаётся прошедшим.
    private mutating func applyRestNow(at t: TimeInterval) {
        guard phase == .rest, duration != nil, plan.indices.contains(step) else { return }
        duration = TimeInterval(restAfter(step))
    }

    mutating func apply(_ edit: PlanEdit, at t: TimeInterval) {
        guard phase != .none, phase != .done else { return }
        let from = editFrom
        let standing = phase == .exercise || phase == .intro
        switch edit {
        case .removeExercise(let ex, let ph):
            let hitCurrent = standingOn(ex, ph)
            let next = plan.enumerated().filter { !($0.offset >= from && $0.element.exerciseId == ex && $0.element.phase == ph) }.map(\.element)
            guard !next.isEmpty else { return }
            plan = next; dropOverridesAhead()
            if hitCurrent { reenter(at: t, exercise: true) }
        case .removePhase(let ph):
            let hitCurrent = standing && plan.indices.contains(step) && plan[step].phase == ph
            let next = plan.enumerated().filter { !($0.offset >= from && $0.element.phase == ph) }.map(\.element)
            guard !next.isEmpty else { return }
            plan = next; dropOverridesAhead()
            // Впереди ничего не осталось (убрали заминку, стоя в ней) — тренировка закончена.
            if hitCurrent { reenter(at: t, exercise: false) }
        case .setRoutine(let ph, let items): setRoutine(ph, items, at: t)

        case .setRest(let ex, let ph, let sec):
            let v = max(0, min(Self.maxRest, sec))
            for i in plan.indices where ahead(i, ex, ph) && plan[i].side != .left {   // между «левой» и «правой» отдыха нет
                plan[i].restSec = v; plan[i].restUser = true
            }
            // Отдых идёт после этого упражнения прямо сейчас — меняем его сразу.
            if phase == .rest, plan.indices.contains(step), plan[step].exerciseId == ex, plan[step].phase == ph, plan[step].side != .left {
                plan[step].restSec = v; plan[step].restUser = true
                applyRestNow(at: t)
            }
        case .setReps(let ex, let ph, let reps):
            let v = max(1, min(Self.maxReps, reps))
            for i in plan.indices where ahead(i, ex, ph) && plan[i].type == .reps {
                plan[i].reps = v; overrides[i] = nil
                if plan[i].isVolume { plan[i].targetReps = v * plan[i].volumeSets }
            }
            syncSetsVolume(at: t)
        case .setDuration(let ex, let ph, let sec):
            let v = max(5, min(3600, sec))
            for i in plan.indices where ahead(i, ex, ph) && plan[i].type == .time { plan[i].duration = v }
            if phase == .exercise, plan.indices.contains(step), plan[step].exerciseId == ex, plan[step].phase == ph, plan[step].type == .time {
                enterExercise(step, at: t)
            }
        case .setSets(let ex, let ph, let total):
            let volume = plan.indices.filter { ahead($0, ex, ph) && plan[$0].isVolume }
            if volume.isEmpty { setSets(ex, ph, total: total) }
            for i in volume {
                plan[i].volumeSets = max(1, min(100, total)); plan[i].targetReps = plan[i].reps * plan[i].volumeSets
            }
            syncSetsVolume(at: t)
        case .setVolume(let ex, let ph, let total):
            for i in plan.indices where ahead(i, ex, ph) && plan[i].isVolume {
                plan[i].targetReps = max(1, min(Self.maxReps, total)); plan[i].noPlannedReps = false
            }
            syncSetsVolume(at: t)
        case .setBySets(let on): setBySets(on, at: t)
        case .setAutoRest(let on): setAutoRest(on, at: t)
        case .setAdaptive(let on): options.adaptiveTime = on
        case .setSideRest(let sec):
            sideRestNow = max(0, min(Self.maxRest, sec))
            applySideRest()
            applyRestNow(at: t)
        case .setWeight(let ex, let kg): setWeight(ex, kg: kg)
        case .swap(let a, let b, let ph):
            swapBlocks(a, b, ph)
            if phase == .exercise { enterExercise(step, at: t) }
        case .move(let f, let to, let ph): moveBlock(f, to, ph)
        case .addRound: if !plan.contains(where: \.bySets) { addRound() }
        case .setRounds(let n): if !plan.contains(where: \.bySets) { setRounds(n) }
        case .replace(let ex, let ph, let spec): replace(ex, ph, spec, at: t)
        case .variant(let ex, let ph, let spec):
            for i in plan.indices where ahead(i, ex, ph) {
                plan[i].exerciseId = spec.id; plan[i].name = spec.nameRu; plan[i].voiceId = spec.legacyId ?? ""
                plan[i].weighted = spec.isWeighted ?? false; plan[i].perSide = spec.perSide ?? false
                if spec.perSide != true { plan[i].side = nil }
            }
        case .add(let after, let ph, let spec): add(after, ph, spec)
        case .globalRest(let v):
            options.restOverride = v.map { max(0, min(Self.maxRest, $0)) }
            for i in plan.indices where plan[i].restUser { plan[i].restUser = false }
            applyRestNow(at: t)
        case .setCycleRest(let v):
            options.cycleRestOverride = v.map { max(0, min(Self.maxRest, $0)) }
            applyRestNow(at: t)
        case .restore:
            // Из исходного плана убираем то, что уже сделано (по упражнению, части, кругу и стороне); остальное — как было задумано.
            var rest = original
            for s in plan[..<from] {
                if let k = rest.firstIndex(where: { $0.exerciseId == s.exerciseId && $0.phase == s.phase && $0.setIndex == s.setIndex && $0.side == s.side }) { rest.remove(at: k) }
            }
            let hitCurrent = standing && plan.indices.contains(step)
            plan = Array(plan[..<from]) + rest
            options.restOverride = originalOptions.restOverride
            options.cycleRestOverride = originalOptions.cycleRestOverride
            applySideRest()
            dropOverridesAhead()
            if hitCurrent { step = min(step, max(0, plan.count - 1)); reenter(at: t, exercise: phase == .exercise) }
        }
    }

    /// Идущему упражнению на повторы отсчёт даётся с момента нажатия: задним числом оно не уходит.
    private mutating func setAutoRest(_ on: Bool, at t: TimeInterval) {
        options.autoRest = on
        guard phase == .exercise, plan.indices.contains(step) else { return }
        if !movesByItself(plan[step]) { duration = nil }
        else if duration == nil { duration = t - phaseStart + TimeInterval(manualAllowance ?? planSeconds(effective(step))) }
    }

    /// Отдых между левой и правой стороной — с текущего шага и дальше; пройденные не трогаем.
    private mutating func applySideRest() {
        guard let v = sideRestNow else { return }
        for i in plan.indices {
            plan[i].sideRest = v
            if i >= step, plan[i].phase == .main, plan[i].side == .left { plan[i].restSec = v }
        }
    }

    private mutating func setRoutine(_ ph: PlanStep.Phase, _ items: [PlanItem], at t: TimeInterval) {
        guard ph != .main, !items.isEmpty, plan.indices.contains(step) else { return }
        let running = plan[step].phase == ph
        // Разминку меняют только пока она идёт.
        if ph == .warmup && !running { return }
        var fresh: [PlanStep] = []
        for it in items { pushSplit(&fresh, it, cycle: 1, totalSets: 1, phase: ph, rest: 0) }
        let start = plan.firstIndex { $0.phase == ph } ?? plan.count
        let end = start + plan[start...].prefix { $0.phase == ph }.count
        plan.replaceSubrange(start..<end, with: fresh)
        overrides = overrides.filter { $0.key < start }
        guard running else { return }
        // Отметки прежнего набора снимаются: его шагов в плане больше нет.
        while let last = log.last, last.index >= start { log.removeLast(); results.removeLast() }
        enterStep(start, at: t)
    }

    // MARK: порядок

    private func rounds(_ ph: PlanStep.Phase) -> [Int] {
        var seen: [Int] = []
        let f = editFrom
        guard f < plan.count else { return [] }
        for i in f..<plan.count where plan[i].phase == ph && !seen.contains(plan[i].setIndex) { seen.append(plan[i].setIndex) }
        return seen
    }

    private func indices(round r: Int, _ ph: PlanStep.Phase) -> [Int] {
        let f = editFrom
        guard f < plan.count else { return [] }
        return (f..<plan.count).filter { plan[$0].phase == ph && plan[$0].setIndex == r }
    }

    private mutating func swapBlocks(_ a: String, _ b: String, _ ph: PlanStep.Phase) {
        for r in rounds(ph) {
            let idxs = indices(round: r, ph)
            let aIdx = idxs.filter { plan[$0].exerciseId == a }, bIdx = idxs.filter { plan[$0].exerciseId == b }
            guard let a0 = aIdx.first, let b0 = bIdx.first else { continue }
            let positions = (aIdx + bIdx).sorted()
            let blockA = aIdx.map { plan[$0] }, blockB = bIdx.map { plan[$0] }
            let ordered = a0 < b0 ? blockB + blockA : blockA + blockB
            for (k, pos) in positions.enumerated() { plan[pos] = ordered[k] }
        }
        dropOverridesAhead()
    }

    private mutating func moveBlock(_ from: String, _ to: String, _ ph: PlanStep.Phase) {
        guard from != to else { return }
        for r in rounds(ph) {
            let idxs = indices(round: r, ph)
            guard !idxs.isEmpty else { continue }
            let block = idxs.map { plan[$0] }
            var order: [String] = []
            for s in block where !s.exerciseId.isEmpty && !order.contains(s.exerciseId) { order.append(s.exerciseId) }
            guard let f = order.firstIndex(of: from), let t = order.firstIndex(of: to) else { continue }
            let moved = order.remove(at: f); order.insert(moved, at: t)
            var rebuilt: [PlanStep] = []
            for id in order { rebuilt += block.filter { $0.exerciseId == id } }
            let rests = block.map(\.restSec)    // отдых остаётся привязан к позиции
            for k in rebuilt.indices { rebuilt[k].restSec = rests[k] }
            for (k, pos) in idxs.enumerated() { plan[pos] = rebuilt[k] }
        }
        dropOverridesAhead()
    }

    // MARK: подходы и круги

    private mutating func setSets(_ ex: String, _ ph: PlanStep.Phase, total: Int) {
        let want = max(1, min(30, total))
        let protectTo = phase == .exercise ? step : editFrom - 1
        var out: [PlanStep] = []
        var i = 0
        while i < plan.count {
            let st = plan[i]
            guard st.exerciseId == ex, st.phase == ph else { out.append(st); i += 1; continue }
            let start = i
            var block: [PlanStep] = []
            while i < plan.count, plan[i].exerciseId == ex, plan[i].phase == ph, plan[i].setIndex == st.setIndex { block.append(plan[i]); i += 1 }
            // Подход — по номеру: «левая/правая» делят один номер на два шага.
            var units: [[PlanStep]] = [], unitStart: [Int] = []
            for (k, b) in block.enumerated() {
                if let last = units.last, (last[0].setNo ?? 1) == (b.setNo ?? 1), last.count < 2, last[0].side == .left, b.side == .right {
                    units[units.count - 1].append(b)
                } else { units.append([b]); unitStart.append(start + k) }
            }
            let frozen = unitStart.filter { $0 <= protectTo }.count
            let keep = max(want, max(1, frozen))                       // ниже уже сделанного не опускаем
            let tailRest = units.last!.last!.restSec
            let midRest = units.count > 1 ? max(units[0].last!.restSec, 0) : max(tailRest, 30)
            func baseId(_ s: PlanStep) -> String { s.id.replacingOccurrences(of: "(-s\\d+)+$", with: "", options: .regularExpression) }
            var next = Array(units.prefix(keep))
            while next.count < keep {
                let src = units.last!
                let n = next.count + 1
                next.append(src.enumerated().map { k, x in var y = x; y.id = "\(baseId(x))-s\(n)-n\(k)"; return y })
            }
            for u in next.indices {
                let isLast = u == next.count - 1
                for k in next[u].indices {
                    next[u][k].setNo = u + 1; next[u][k].setsTotal = next.count
                    if k == next[u].count - 1 { next[u][k].restSec = isLast ? tailRest : midRest }
                }
            }
            out += next.flatMap { $0 }
        }
        plan = out; dropOverridesAhead()
    }

    private var mainRounds: Int { plan.first { $0.phase == .main }?.totalSets ?? 1 }

    private var currentRound: Int {
        if plan.indices.contains(step), plan[step].phase == .main { return plan[step].setIndex }
        if plan.indices.contains(step + 1), plan[step + 1].phase == .main { return plan[step + 1].setIndex }
        let anyMainAhead = plan.indices.contains(step) && plan[step...].contains { $0.phase == .main }
        return anyMainAhead ? 1 : mainRounds
    }

    private mutating func addRound() {
        let total = mainRounds
        let last = plan.filter { $0.phase == .main && $0.setIndex == total }
        guard !last.isEmpty, let lastIdx = plan.lastIndex(where: { $0.phase == .main }) else { return }
        let nt = total + 1
        let hasCooldown = plan.contains { $0.phase == .cooldown }
        let copy = last.enumerated().map { k, s -> PlanStep in
            var c = s; c.id = "\(s.id)-r\(nt)"; c.setIndex = nt; c.totalSets = nt
            c.restSec = k == last.count - 1 ? (hasCooldown ? 60 : 0) : s.restSec
            return c
        }
        var out = plan.map { s -> PlanStep in var t = s; if t.phase == .main { t.totalSets = nt }; return t }
        if out[lastIdx].phase == .main { out[lastIdx].restSec = max(out[lastIdx].restSec, 90) }   // снова отдых между кругами
        out.insert(contentsOf: copy, at: lastIdx + 1)
        plan = out
    }

    private mutating func setRounds(_ n: Int) {
        let cur = mainRounds
        if n > cur { for _ in cur..<min(n, cur + 5) { addRound() }; return }
        let clamped = max(currentRound, min(cur, max(1, n)))
        guard clamped != cur else { return }
        let hasCooldown = plan.contains { $0.phase == .cooldown }
        let kept = plan.filter { !($0.phase == .main && $0.setIndex > clamped) }
        plan = kept.enumerated().map { i, s in
            guard s.phase == .main else { return s }
            var t = s
            let isLastMain = kept[(i + 1)...].allSatisfy { $0.phase != .main }
            t.totalSets = clamped
            if isLastMain { t.restSec = hasCooldown ? 60 : 0 }   // последнее упражнение перетекает в заминку или конец
            return t
        }
        dropOverridesAhead()
    }

    // MARK: замена и добавление

    private var sideRest: Int { plan.compactMap(\.sideRest).first ?? 0 }

    private func item(_ spec: ExerciseSpec, id: String) -> PlanItem {
        PlanItem(id: id, reps: spec.defaultReps, durationSec: spec.defaultDurationSec, exercise: spec)
    }

    /// Круги упражнения впереди: подряд идущие шаги с тем же упражнением и номером круга.
    private func blocks(of ex: String, _ ph: PlanStep.Phase) -> [Range<Int>] {
        var out: [Range<Int>] = []
        var i = editFrom
        while i < plan.count {
            guard plan[i].exerciseId == ex, plan[i].phase == ph else { i += 1; continue }
            let start = i
            while i < plan.count, plan[i].exerciseId == ex, plan[i].phase == ph, plan[i].setIndex == plan[start].setIndex { i += 1 }
            out.append(start..<i)
        }
        return out
    }

    /// Заменить упражнение (во всех оставшихся кругах) выбранным. Шаги собираются заново:
    /// «левая/правая», повторы и время — от нового, чужое вручную выставленное не переносится.
    private mutating func replace(_ ex: String, _ ph: PlanStep.Phase, _ spec: ExerciseSpec, at t: TimeInterval) {
        let hitCurrent = standingOn(ex, ph)
        for r in blocks(of: ex, ph).reversed() {
            let old = Array(plan[r])
            var out: [PlanStep] = []
            var i = 0
            while i < old.count {   // подход = один шаг или пара «левая/правая»
                let pair = i + 1 < old.count && old[i].side == .left && old[i + 1].side == .right
                let unit = Array(old[i..<(i + (pair ? 2 : 1))])
                let before = out.count
                pushSplit(&out, item(spec, id: spec.id), cycle: unit[0].setIndex, totalSets: unit[0].totalSets, phase: ph, rest: unit.last!.restSec, sideRest: sideRest)
                for k in before..<out.count { out[k].sideRest = sideRest; out[k].setNo = unit[0].setNo; out[k].setsTotal = unit[0].setsTotal; out[k].id += "-s\(unit[0].setNo ?? 1)" }
                for k in before..<out.count {
                    keepSetsMode(&out[k], like: unit[0])
                    keepVolumeLeft(&out[k], of: unit[0])
                }
                i += unit.count
            }
            plan.replaceSubrange(r, with: out)
        }
        dropOverridesAhead()
        if hitCurrent { enterExercise(step, at: t) }
    }

    /// Добавить упражнение ПОСЛЕ данного — в каждый оставшийся круг, чтобы стало частью связки, а не разовой вставкой.
    private mutating func add(_ after: String, _ ph: PlanStep.Phase, _ spec: ExerciseSpec) {
        var places = blocks(of: after, ph)
        // На отдыхе после этого упражнения оно уже сделано, но добавленное должно пойти следующим.
        if phase == .rest, !repeating, plan.indices.contains(step), plan[step].exerciseId == after, plan[step].phase == ph { places.insert(step..<(step + 1), at: 0) }
        for r in places.reversed() {
            let last = plan[r.upperBound - 1]
            var out: [PlanStep] = []
            // у односторонних повторы чётные — иначе на две стороны не делится поровну
            var s = spec
            if s.perSide == true, s.exerciseType == "REPS", let d = s.defaultReps, d % 2 == 1 { s.defaultReps = d + 1 }
            pushSplit(&out, item(s, id: "added-\(spec.id)"), cycle: last.setIndex, totalSets: last.totalSets, phase: ph, rest: last.restSec, sideRest: sideRest)
            for k in out.indices { out[k].sideRest = sideRest; out[k].id += "-\(r.upperBound)"; out[k].setNo = 1; out[k].setsTotal = 1 }
            for k in out.indices {
                keepSetsMode(&out[k], like: last)
                // Добавили небольшое после большого объёма — это обычный подход, а не порции.
                if last.isVolume, out[k].type == .reps, out[k].reps < PlanStep.volumeFrom { out[k].targetReps = nil; out[k].volumeSets = 1; out[k].restSec = 60 }
            }
            plan.insert(contentsOf: out, at: r.upperBound)
        }
        dropOverridesAhead()
    }

    // MARK: режим «По подходам»

    /// Замена и добавление не должны молча возвращать круговые правила.
    private func keepSetsMode(_ s: inout PlanStep, like old: PlanStep) {
        guard old.bySets, s.phase == .main else { return }
        s.bySets = true
        guard old.isVolume else { return }   // обычный подход: своё число и отдых по таймеру
        s.restSec = 0; s.volumeSets = old.volumeSets
        if s.type == .reps && !s.noPlannedReps { s.targetReps = s.reps * s.volumeSets }
    }

    /// Замена в «подходах»: сделанная доля объёма остаётся сделанной, новому упражнению достаётся остаток.
    private func keepVolumeLeft(_ s: inout PlanStep, of old: PlanStep) {
        guard s.bySets, s.type == .reps, old.type == .reps, let goal = old.targetReps, goal > 0 else { return }
        if s.noPlannedReps { s.noPlannedReps = false; s.reps = old.reps }   // своих повторов нет — берём прежние
        let left = max(0, goal - (accum[old.id] ?? 0))
        // Объём вписан числом — новому достаётся тот же остаток; иначе — его собственный объём, минус сделанная доля.
        let whole = goal == old.reps * old.volumeSets ? s.reps * s.volumeSets : goal
        s.targetReps = max(1, (whole * left + goal - 1) / goal)
    }

    /// Смена формата по ходу: меняется только оставшаяся основная часть, сделанное идёт в зачёт.
    private mutating func setBySets(_ on: Bool, at t: TimeInterval) {
        let from = editFrom
        guard from < plan.count else { return }
        let range = (from..<plan.count).filter { plan[$0].phase == .main }
        guard let first = range.first, let last = range.last, range.contains(where: { plan[$0].bySets != on }) else { return }
        // Порядок упражнений — как в тренировке, а не с того места, где застала смена.
        var order: [String] = []
        for s in plan where s.phase == .main && !order.contains(s.exerciseId) { order.append(s.exerciseId) }
        order = order.filter { ex in range.contains { plan[$0].exerciseId == ex } }
        let cur = range.map { plan[$0] }
        var fresh: [PlanStep] = []
        if on {
            for ex in order {
                let mine = cur.filter { $0.exerciseId == ex }
                guard var st = mine.first else { continue }
                if st.type == .time {
                    fresh += mine.enumerated().map { k, x in var y = x; y.bySets = true; y.totalSets = 1; y.setIndex = 1; y.setNo = k + 1; y.setsTotal = mine.count; return y }
                    continue
                }
                let done = results.filter { !$0.skipped && $0.phase == .main && $0.name == st.name }
                let doneReps = done.reduce(0) { $0 + $1.reps }
                // Небольшие числа остаются подходами со своим числом: в порции уходит только большой объём.
                if st.reps < PlanStep.volumeFrom, st.targetReps == nil {
                    fresh += mine.enumerated().map { k, x in
                        var y = x
                        y.bySets = true; y.totalSets = 1; y.setIndex = 1
                        y.setNo = done.count + k + 1; y.setsTotal = done.count + mine.count
                        if y.restSec == 0 { y.restSec = 60 }
                        return y
                    }
                    continue
                }
                st.bySets = true; st.restSec = 0; st.totalSets = 1; st.setIndex = 1; st.setNo = nil; st.setsTotal = nil
                st.volumeSets = mine.count + done.count
                st.targetReps = mine.reduce(0) { $0 + $1.reps } + doneReps
                st.id += "-sets"
                accum[st.id] = doneReps
                fresh.append(st)
            }
        } else {
            // Начатая в «подходах»: кругов столько, сколько подходов было задумано (одним числом — не больше десяти).
            let circuitRounds = original.filter { $0.phase == .main && !$0.bySets }.map(\.setIndex).max()
            let sets = original.filter { $0.phase == .main && $0.bySets }.map { $0.type == .reps && $0.targetReps != nil ? $0.volumeSets : $0.setsTotal ?? 1 }.max() ?? 1
            let cap = circuitRounds ?? (sets > 1 ? sets : 10)
            // Очередь упражнения — подходы; подход на две стороны — пара «левая/правая», её не разрывают.
            let queues: [[[PlanStep]]] = order.map { ex in
                let mine = cur.filter { $0.exerciseId == ex }
                guard let st = mine.first else { return [] }
                if st.type == .time || st.targetReps == nil {
                    var units: [[PlanStep]] = []
                    for x in mine {
                        var y = x; y.bySets = false
                        if y.side != .left { y.restSec = 60 }
                        if y.side == .right, units.last?.last?.side == .left { units[units.count - 1].append(y) } else { units.append([y]) }
                    }
                    return units
                }
                // Упражнение может стоять в тренировке дважды — складывается весь его остаток.
                var left = mine.reduce(0) { $0 + max(0, ($1.targetReps ?? 0) - (accum[$1.id] ?? 0)) }
                let portion = circuitRounds != nil ? max(1, st.reps) : max(max(1, st.reps), (left + cap - 1) / cap)
                var out: [[PlanStep]] = []
                while left > 0 {
                    var y = st
                    y.bySets = false; y.targetReps = nil; y.restSec = 60; y.reps = min(left, portion); y.id = "\(st.id)-c\(out.count + 1)"
                    left -= y.reps
                    out.append([y])
                }
                return out
            }
            // Тренировка была круговой — кругов столько же, сколько в ней, подходы внутри круга.
            let most = queues.map(\.count).max() ?? 0
            let rounds = min(most, cap)
            for r in 0..<rounds {
                for units in queues {
                    // Поровну по кругам, лишнее — в первые.
                    let base = units.count / rounds, extra = units.count % rounds
                    let count = base + (r < extra ? 1 : 0)
                    let from = r * base + min(r, extra)
                    for k in 0..<count {
                        for var y in units[from + k] {
                            y.setIndex = r + 1; y.totalSets = rounds; y.setNo = k + 1; y.setsTotal = count
                            fresh.append(y)
                        }
                    }
                }
            }
        }
        plan.replaceSubrange(first...last, with: fresh)
        dropOverridesAhead()
        repeating = false
        step = min(first, plan.count)
        if step >= plan.count { phase = .done; duration = nil; return }
        enterExercise(step, at: t)
    }

    // MARK: пропуск

    /// «Пропустить упражнение». Недоделанное с повторами в основной части засчитывается, остальное — пропуск.
    mutating func skip(at t: TimeInterval, reps: Int) {
        guard phase == .exercise, plan.indices.contains(step) else { return }
        let cur = effective(step)
        if cur.phase == .main, cur.type == .reps, reps > 0 {
            if cur.isVolume {   // «пропустить» в подходах: порция засчитана, объём дальше не добирается
                results.append(StepResult(id: cur.id, name: cur.name, phase: cur.phase, reps: reps, seconds: Int((t - phaseStart).rounded()), round: cur.setIndex, endedAt: Int(t.rounded())))
                results[results.count - 1].sides = cur.sides
                results[results.count - 1].weightKg = weights[cur.weightKey]
                accum[cur.id, default: 0] += reps
                log.append((step, reps))
                repeating = false
                enterSetsRest(at: t)
                return
            }
            finishExercise(at: t, reps: reps); return
        }
        if revisit != nil { ahead.removeLast() }   // вернулись и говорят «пропустил» — прежняя запись заменяется пропуском
        skippedCount += 1
        // Шаг уходит без результата в итоге: переход как после выполненного, запись помечена пропуском.
        let spent = t - phaseStart
        log.append((step, 0))
        results.append(StepResult(id: cur.id, name: cur.name, phase: cur.phase, reps: 0, seconds: Int(spent.rounded()), skipped: true, round: cur.setIndex, endedAt: Int(t.rounded())))
        repeating = false
        if let next = ahead.last { revisitStep(next.index, at: t); return }
        if cur.isVolume && cur.phase == .main { enterSetsRest(at: t); return }
        let rest = restAfter(step, spent: spent)
        if rest > 0 && step + 1 < plan.count { phase = .rest; phaseStart = t; duration = TimeInterval(rest) }
        else { enterStep(step + 1, at: t) }
    }
}
