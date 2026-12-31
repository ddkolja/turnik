import Foundation

// Перенос `src/lib/sessionPlan.ts` и `exerciseOrder.ts`. Поведение — шаг в шаг (см. характеризующие тесты).
// Семантика `||` из JS (ноль и пусто считаются «нет значения») сохранена намеренно.

/// Настоящий бег считается вверх (человек не знает заранее, сколько выйдет). «Бег с высоким
/// подниманием колен» сюда не входит: это движение на месте. Номера — из старой базы: новый сервер отдаёт их в legacyId.
let runUntilStop: Set<String> = [
    "cmqj65hsz003x597epd91c78c", "cmqj65i3w0041597ecsoi9vuy", "cmqj65hyh003z597ernyvjg2j",
    "fx-Trail_Running_Walking", "fx-Jogging_Treadmill", "fx-Running_Treadmill",
]

private func orZero(_ v: Int?) -> Int { v ?? 0 }
/// JS `a || b`: ноль — «пусто».
private func or(_ a: Int?, _ b: Int) -> Int { (a ?? 0) != 0 ? a! : b }

func runsUntilStop(_ e: ExerciseSpec) -> Bool { runUntilStop.contains(e.legacyId ?? e.id) }

func isMuscleUp(_ e: ExerciseSpec) -> Bool {
    let en = e.nameEn ?? ""
    if en.range(of: #"muscle[\s-]?ups?"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
    return e.nameRu.range(of: #"выход\s+(силой|на\s+две)|силовой\s+выход"#, options: [.regularExpression, .caseInsensitive]) != nil
}

/// Skin the Cat: в разминке и заминке делается один раз, 10 секунд, без подтверждения (T-04).
let skinTheCatSeconds = 10
func isSkinTheCat(_ e: ExerciseSpec) -> Bool {
    if (e.nameEn ?? "").range(of: #"skin[\s-]?the[\s-]?cat"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
    return e.nameRu.range(of: #"скин[\s-]*зе[\s-]*к[эе]т"#, options: [.regularExpression, .caseInsensitive]) != nil
}

/// Выход силой — первым, остальное в прежнем порядке.
func muscleUpFirst(_ items: [PlanItem]) -> [PlanItem] {
    let first = items.filter { isMuscleUp($0.exercise) }
    guard !first.isEmpty else { return items }
    return first + items.filter { !isMuscleUp($0.exercise) }
}

func mapStep(_ ex: PlanItem, cycle c: Int, totalSets: Int, phase: PlanStep.Phase, restSec: Int) -> PlanStep {
    let d = ex.exercise
    let planned = or(ex.reps, or(d.defaultReps, 0))
    let type: PlanStep.StepType
    if phase != .main {
        type = d.exerciseType == "REPS" ? .reps : .time
    } else if let t = d.exerciseType, !t.isEmpty {
        type = t == "TIME" ? .time : .reps
    } else {
        let hasTime = or(ex.durationSec, orZero(d.defaultDurationSec)) != 0
        let hasReps = planned != 0
        type = hasTime && !hasReps ? .time : .reps
    }
    var s = PlanStep(id: "\(ex.id)-c\(c)", name: d.nameRu, type: type,
                     duration: or(ex.durationSec, or(d.defaultDurationSec, 30)),
                     reps: planned != 0 ? planned : 10, restSec: restSec,
                     phase: phase, setIndex: c, totalSets: totalSets)
    if phase != .main, isSkinTheCat(d) { s.type = .time; s.duration = skinTheCatSeconds }
    s.amrap = ex.amrap ?? false
    s.targetReps = (ex.targetReps ?? 0) > 0 ? ex.targetReps : nil
    s.countUp = runsUntilStop(d)
    s.perSide = d.perSide ?? false
    s.exerciseId = d.id
    s.voiceId = d.legacyId ?? ""
    s.noPlannedReps = planned == 0
    s.weighted = d.isWeighted ?? false
    s.planWeightKg = max(0, ex.weightKg ?? 0)
    return s
}

/// Упражнение «на каждую сторону» на время → два шага: сначала одна сторона, потом другая.
func pushSplit(_ out: inout [PlanStep], _ ex: PlanItem, cycle c: Int, totalSets: Int, phase: PlanStep.Phase, rest: Int, sideRest: Int = 0) {
    let d = ex.exercise
    // На повторы — одно упражнение на обе стороны (`PlanStep.sides`); на время — два этапа.
    if d.perSide == true, d.exerciseType == "TIME" {
        let dur = or(ex.durationSec, or(d.defaultDurationSec, 30))
        var a = mapStep(ex, cycle: c, totalSets: totalSets, phase: phase, restSec: phase == .main ? sideRest : 0); a.duration = dur; a.side = .left; a.id += "-L"
        var b = mapStep(ex, cycle: c, totalSets: totalSets, phase: phase, restSec: rest); b.duration = dur; b.side = .right; b.id += "-R"
        out += [a, b]
    } else {
        out.append(mapStep(ex, cycle: c, totalSets: totalSets, phase: phase, restSec: rest))
    }
}

/// Разминка + основная (×круги) + заминка.
public func buildPlan(_ input: PlanInput) -> [PlanStep] {
    let cycles = max(1, input.cycles)
    let exactCycle = input.cycleRestExact == true
    let cycleRest = exactCycle ? max(0, input.cycleRestSec) : (input.cycleRestSec != 0 ? input.cycleRestSec : 90)
    let main = muscleUpFirst(input.main)
    let warmIds = Set(input.warmupItems.map(\.exercise.id))
    let cooldown = input.cooldownItems.filter { !warmIds.contains($0.exercise.id) }
    var out: [PlanStep] = []
    let sideRest = max(0, input.sideRestSec ?? 0)

    for it in input.warmupItems { pushSplit(&out, it, cycle: 1, totalSets: 1, phase: .warmup, rest: 0) }

    // По подходам: все подходы упражнения подряд, потом следующее; круги, если они заданы, превращаются в подходы.
    let bySets = input.formatCode == "SETS_REPS"
    if bySets {
        for (idx, ex) in main.enumerated() {
            let rest = idx == main.count - 1 ? 0 : (ex.restFixed == true ? orZero(ex.restSec) : or(ex.restSec, orZero(input.restBetweenExerciseSec)))
            let total = max(1, orZero(ex.sets)) * cycles
            let probe = mapStep(ex, cycle: 1, totalSets: 1, phase: .main, restSec: 0)
            // Большой объём — один шаг, набирают порциями; остальное — обычные подходы со своим числом.
            let goal = probe.targetReps ?? probe.reps * total
            let volume = probe.reps >= PlanStep.volumeFrom || (probe.targetReps != nil && goal >= PlanStep.volumeFrom && goal != probe.reps * total)
            if volume && probe.type == .reps && !probe.noPlannedReps && !probe.amrap {
                var st = probe
                st.bySets = true; st.volumeSets = total
                st.targetReps = goal
                out.append(st)
                continue
            }
            // Сумма вписана своим числом: делим на подходы, остаток — в последнем.
            let custom = probe.type == .reps && !probe.noPlannedReps && !probe.amrap && probe.targetReps != nil && goal != probe.reps * total
            let portion = custom && total == 1 ? goal : max(1, probe.reps)
            let sets = custom ? (goal + portion - 1) / portion : total
            for sIdx in 1...sets {
                let before = out.count
                pushSplit(&out, ex, cycle: 1, totalSets: 1, phase: .main, rest: sIdx == sets ? rest : max(orZero(ex.restSec), 30), sideRest: sideRest)
                for k in before..<out.count where out[k].type == .reps && !probe.amrap {
                    out[k].targetReps = nil
                    if custom { out[k].reps = min(portion, goal - portion * (sIdx - 1)) }
                }
                for k in before..<out.count { out[k].id += sets > 1 ? "-s\(sIdx)" : ""; out[k].setNo = sIdx; out[k].setsTotal = sets; out[k].bySets = true }
            }
        }
    }
    for c in 1...cycles where !bySets {
        for (idx, ex) in main.enumerated() {
            let last = idx == main.count - 1
            let fixed = ex.restFixed == true
            let rest: Int
            if last {
                rest = c < cycles ? (fixed ? orZero(ex.restSec) : (exactCycle ? cycleRest : max(cycleRest, 120))) : 0
            } else {
                rest = fixed ? orZero(ex.restSec) : or(ex.restSec, orZero(input.restBetweenExerciseSec))
            }
            let setsOf = max(1, orZero(ex.sets) != 0 ? orZero(ex.sets) : 1)
            for sIdx in 1...setsOf {
                let lastSet = sIdx == setsOf
                let before = out.count
                pushSplit(&out, ex, cycle: c, totalSets: cycles, phase: .main,
                          rest: lastSet ? rest : max(orZero(ex.restSec), 30), sideRest: sideRest)
                for k in before..<out.count { out[k].setNo = sIdx; out[k].setsTotal = setsOf }
            }
        }
    }
    for it in cooldown { pushSplit(&out, it, cycle: 1, totalSets: 1, phase: .cooldown, rest: 0) }
    for i in out.indices { out[i].sideRest = sideRest }
    return out
}

/// Другой формат перед стартом («переделать под себя»): меняется запись плана, поэтому часы получают то же самое.
public func reformatPlan(_ data: Data, to format: String) -> Data {
    guard var d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          !format.isEmpty, (d["format"] as? String ?? "").uppercased() != format else { return data }
    d["format"] = format
    // Из подходов в круги: столько кругов, сколько было подходов, по одному подходу в круге.
    if format != "SETS_REPS", var main = d["main"] as? [[String: Any]] {
        let most = main.compactMap { $0["sets"] as? Int }.max() ?? 1
        if most > 1 {
            d["cycles"] = max(d["cycles"] as? Int ?? 1, most)
            for i in main.indices { main[i]["sets"] = 1 }
            d["main"] = main
        }
    }
    return (try? JSONSerialization.data(withJSONObject: d)) ?? data
}

/// Личная настройка «отдых между сторонами» перед стартом: пишется в запись плана, поэтому часы получают то же самое.
public func withSideRest(_ data: Data, _ seconds: Int) -> Data {
    guard var d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          (d["sideRestSec"] as? Int ?? 0) != max(0, seconds) else { return data }
    d["sideRestSec"] = seconds > 0 ? seconds : nil
    return (try? JSONSerialization.data(withJSONObject: d, options: .sortedKeys)) ?? data
}

/// Общий отдых, выставленный перед стартом. Межкруговые паузы и финиш не трогаем.
public func applyRestOverride(_ steps: [PlanStep], _ override: Int?) -> [PlanStep] {
    guard let o = override else { return steps }
    return steps.enumerated().map { i, s in
        guard s.phase == .main else { return s }
        let next = i + 1 < steps.count ? steps[i + 1] : nil
        let isCycleRest = next.map { $0.phase == .main && $0.setIndex > s.setIndex } ?? false
        let isFinal = next.map { $0.phase != .main } ?? true
        if isCycleRest || isFinal || s.side == .left { return s }
        var t = s; t.restSec = o; return t
    }
}

/// Шаг в том виде, в каком его ждут часы.
public struct WatchStep: Sendable, Equatable {
    public var id: String, exerciseId: String, name: String, phase: String
    public var round: Int, totalRounds: Int
    public var isTime: Bool, seconds: Int, reps: Int, restSec: Int, perSide: Bool, openEnded: Bool
}

public func toWatchSteps(_ steps: [PlanStep], format: String? = nil, leftSuffix: String = " (левая)", rightSuffix: String = " (правая)") -> [WatchStep] {
    let fmt = (format ?? "").uppercased()
    return steps.enumerated().map { i, s in
        let isTime = s.type == .time
        let maxReps = fmt == "MAX_REPS" && s.phase == .main && !isTime
        let openEnded = maxReps || s.amrap || (!isTime && s.noPlannedReps)
        var name = s.name
        if s.side == .left { name += leftSuffix } else if s.side == .right { name += rightSuffix }
        let reps = maxReps ? 0 : (isTime ? 0 : s.reps)
        return WatchStep(id: "\(s.exerciseId)-\(s.phase.rawValue)-\(s.setIndex)-\(i)", exerciseId: s.exerciseId,
                         name: name, phase: s.phase.rawValue, round: s.setIndex, totalRounds: s.totalSets,
                         isTime: isTime, seconds: isTime ? s.duration : 0, reps: reps, restSec: s.restSec,
                         perSide: s.perSide, openEnded: openEnded)
    }
}

/// «Дальше» на экране: ближайшие `limit` упражнений с числами. Две стороны одного упражнения — одной строкой:
/// сумма и по сторонам («30 · 15/15»; по времени — «60 с · 30/30»). `overrides` — повторы, выставленные руками, по номеру шага.
public func upcomingLabels(_ plan: [PlanStep], from: Int, overrides: [Int: Int] = [:], limit: Int = 3, weight: (Int) -> Double = { _ in 0 }, sec: String = "с", kilo: String = "кг") -> [(name: String, count: String)] {
    var out: [(name: String, count: String)] = []
    var j = max(0, from)
    func num(_ k: Int) -> Int { plan[k].type == .time ? plan[k].duration : (overrides[k] ?? plan[k].reps) }
    while j < plan.count, out.count < limit {
        let p = plan[j], kg = weight(j)
        let load = kg > 0 ? " · \(kg == kg.rounded() ? String(Int(kg)) : String(kg)) \(kilo)" : ""
        if p.side == .left, j + 1 < plan.count, plan[j + 1].side == .right, plan[j + 1].exerciseId == p.exerciseId {
            let a = num(j), b = num(j + 1)
            let sum = p.type == .time ? "\(a + b) \(sec)" : "\(a + b)"
            out.append((p.name, "\(sum) · \(a)/\(b)" + load)); j += 2; continue
        }
        let n = num(j)
        let count = p.type == .time ? "\(n) \(sec)" : n <= 0 ? "" : p.sides == 2 ? "\(2 * n) · \(n)/\(n)" : "\(n)"
        out.append((p.name, count.isEmpty ? String(load.dropFirst(3)) : count + load)); j += 1
    }
    return out
}
