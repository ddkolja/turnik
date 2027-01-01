import Foundation

// Порядок и отдых основной части. У каждого формата своя функция: правка одного не трогает другие.
// Слова владельца — ARCHITECTURE.md, раздел «Форматы»; закреплены в FormatContractTests.

/// Круговая и форматы на её основе: все упражнения по очереди, большой отдых после последнего упражнения круга.
func circuitSteps(_ out: inout [PlanStep], _ input: PlanInput, _ main: [PlanItem], cycles: Int, sideRest: Int) {
    let exactCycle = input.cycleRestExact == true
    let cycleRest = exactCycle ? max(0, input.cycleRestSec) : (input.cycleRestSec != 0 ? input.cycleRestSec : 90)
    // Круги из разных упражнений уже расписаны строками: проходим их один раз. Иначе весь список повторяется.
    let numbers = Set(input.main.compactMap(\.roundNo)).sorted()
    let ownRounds = numbers.count > 1 && input.main.allSatisfy { $0.roundNo != nil }
    let rounds = ownRounds ? numbers.map { r in muscleUpFirst(input.main.filter { $0.roundNo == r }) } : Array(repeating: main, count: cycles)
    for (n, items) in rounds.enumerated() {
        for (idx, ex) in items.enumerated() {
            let fixed = ex.restFixed == true
            let rest: Int
            if idx == items.count - 1 {
                let big = fixed && !ownRounds ? orZero(ex.restSec) : (exactCycle ? cycleRest : max(cycleRest, 120))
                rest = n + 1 < rounds.count ? big : 0
            } else {
                rest = fixed ? orZero(ex.restSec) : or(ex.restSec, orZero(input.restBetweenExerciseSec))
            }
            let sets = max(1, orZero(ex.sets))
            for k in 1...sets {
                let before = out.count
                pushSplit(&out, ex, cycle: n + 1, totalSets: rounds.count, phase: .main, rest: k == sets ? rest : max(orZero(ex.restSec), 30), sideRest: sideRest)
                for i in before..<out.count { out[i].setNo = k; out[i].setsTotal = sets; out[i].ownRounds = ownRounds }
            }
        }
    }
}

/// «Подходы»: 40, отдых, 40, отдых, 40, отдых, следующее упражнение. Круги, если заданы, становятся подходами.
func setSteps(_ out: inout [PlanStep], _ main: [PlanItem], cycles: Int, between: Int, sideRest: Int, ladder: Bool = false) {
    for ex in main {
        let rest = ex.restFixed == true ? orZero(ex.restSec) : or(ex.restSec, between)
        let total = setsCount(ex, cycles: cycles)
        for n in 1...(total ?? 1) {
            let before = out.count
            pushSplit(&out, ex, cycle: 1, totalSets: 1, phase: .main, rest: n == total || total == nil || rest > 0 ? rest : (between > 0 ? between : 30), sideRest: sideRest)
            for k in before..<out.count {
                if n > 1 { out[k].id += "-s\(n)" }
                out[k].setNo = n; out[k].setsTotal = total ?? 1; out[k].bySets = true
                if total != nil { out[k].targetReps = nil }
                if ladder { out[k].makeRung() }
            }
        }
    }
}

/// Сколько подходов; nil — задано большое общее число, которое на подходы не раскладывается.
private func setsCount(_ ex: PlanItem, cycles: Int) -> Int? {
    let own = max(1, orZero(ex.sets)) * (ex.roundNo == nil ? cycles : 1), goal = orZero(ex.targetReps), reps = orZero(ex.reps)
    guard goal > 0, reps * own != goal else { return own }
    guard reps > 0, goal <= reps * 30 else { return nil }
    return (goal + reps - 1) / reps
}

/// «Сумма»: один шаг на упражнение с общим числом, добил одно — следующее.
func sumSteps(_ out: inout [PlanStep], _ main: [PlanItem]) {
    for ex in main {
        var st = mapStep(ex, cycle: 1, totalSets: 1, phase: .main, restSec: 0)
        let sets = max(1, orZero(ex.sets))
        st.isSum = true; st.volumeSets = sets
        st.targetReps = st.targetReps ?? st.reps * sets
        out.append(st)
    }
}

/// «Круг 2 из 4» или «подход 3 из 5». Строки одного упражнения подряд с разными числами (10, 20, 30…) — подходы по порядку.
public func setMark(_ plan: [PlanStep], at i: Int) -> RoundMark? {
    guard plan.indices.contains(i) else { return nil }
    let s = plan[i]
    guard s.bySets, s.phase == .main else { return s.roundMark }
    let same = { (x: PlanStep) in x.phase == .main && x.exerciseId == s.exerciseId }
    var a = i, b = i
    while a > 0, same(plan[a - 1]) { a -= 1 }
    while b + 1 < plan.count, same(plan[b + 1]) { b += 1 }
    let run = plan[a...b].enumerated().filter { $0.element.side != .right }
    guard run.filter({ ($0.element.setNo ?? 1) == 1 }).count > 1 else { return s.isLadder ? nil : s.roundMark }
    return RoundMark(kind: s.isLadder ? .rung : .set, number: run.filter { $0.offset <= i - a }.count, total: run.count)
}

/// «Подходы»: шаги, стоящие подряд с одним упражнением, — одна строка записи («Отжимания 40, 40, 40»), а не три.
public func setLines(_ plan: [PlanStep]) -> [String: String] {
    var out: [String: String] = [:], line = "", ex = ""
    for s in plan where s.phase == .main {
        if !s.bySets { ex = ""; continue }
        if s.exerciseId != ex { ex = s.exerciseId; line = s.id }
        out[s.id] = line
    }
    return out
}

extension PlanStep {
    /// Ступень лесенки: число ступени — цель, её добирают порциями.
    mutating func makeRung() {
        isLadder = true
        targetReps = type == .reps ? reps : nil
    }

    /// «На максимум»: повторы вписывают после подхода, планка и другое на время идёт секундомером вверх, пока не остановишь.
    mutating func goToMax() {
        toMax = true; targetReps = nil
        if type == .time { countUp = true }
    }
}
