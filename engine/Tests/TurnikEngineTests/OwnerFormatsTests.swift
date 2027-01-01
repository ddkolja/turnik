import Testing
import Foundation
@testable import TurnikEngine

// Форматы словами владельца (31.12.2026): круговая, подходы, круги из разных упражнений.

private let t0 = Date(timeIntervalSince1970: 5_000_000)
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: t0.addingTimeInterval(s), kind: k) }
private func item(_ ex: String, _ reps: Int, sets: Int = 1, rest: Int = 60, round: Int? = nil, n: Int = 0) -> PlanItem {
    var i = PlanItem(id: "\(ex)-\(round ?? 0)-\(n)", reps: reps, restSec: rest, sets: sets, exercise: ExerciseSpec(id: ex, nameRu: ex, exerciseType: "REPS"))
    i.roundNo = round
    return i
}
private func plan(_ items: [PlanItem], _ format: String, cycles: Int = 1, cycleRest: Int = 240) -> [PlanStep] {
    var p = PlanInput(main: items, cycles: cycles, cycleRestSec: cycleRest, format: format); p.cycleRestExact = true
    return buildPlan(p)
}
private func run(_ p: [PlanStep], _ e: [Event], _ now: Double) -> WorkoutState { reduce(plan: p, events: e, now: t0.addingTimeInterval(now)) }

@Suite("Подходы: 40, отдых, 40, отдых, 40, отдых, следующее упражнение")
struct PlainSetsTests {
    private let p = plan([item("push", 40, sets: 3), item("squat", 100, sets: 3)], "SETS_REPS")

    @Test("порядок, числа и «подход 2 из 3»; никакого общего объёма")
    func order() {
        #expect(p.map(\.exerciseId) == ["push", "push", "push", "squat", "squat", "squat"])
        #expect(p.map(\.reps) == [40, 40, 40, 100, 100, 100])
        #expect(p.allSatisfy { $0.targetReps == nil && $0.bySets && !$0.isSum })
        #expect(setMark(p, at: 1) == RoundMark(kind: .set, number: 2, total: 3))
        #expect(setMark(p, at: 3) == RoundMark(kind: .set, number: 1, total: 3))
    }

    @Test("после подхода обычный отдых по таймеру, потом сам начинается следующий подход")
    func timedRest() {
        let done = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 40), 100)]
        let resting = run(p, done, 110)
        #expect(resting.phase == .rest && resting.phaseRemaining == 50)
        let next = run(p, done, 161)
        #expect(next.phase == .exercise && next.stepIndex == 1)
    }

    @Test("сделал меньше — подход всё равно закончен, добирать не заставляют")
    func fewer() {
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 30), 100), ev(3, .phaseSkipped, 110)], 111)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
        #expect(s.plan.map(\.reps) == [40, 40, 40, 100, 100, 100])   // в следующем подходе снова 40, как в тренировке
    }

    @Test("отдых есть и перед новым упражнением")
    func restBeforeNext() {
        #expect(p[2].restSec == 60)
    }

    @Test("менять можно и повторы, и число подходов")
    func edits() {
        let s = run(p, [ev(1, .started, 0), ev(2, .planEdited(.setSets(exerciseId: "push", phase: .main, total: 5)), 11),
                        ev(3, .planEdited(.setReps(exerciseId: "squat", phase: .main, reps: 80)), 12)], 13)
        #expect(s.plan.filter { $0.exerciseId == "push" }.count == 5)
        #expect(s.plan.filter { $0.exerciseId == "squat" }.map(\.reps) == [80, 80, 80])
        #expect(s.plan.filter { $0.exerciseId == "push" }.allSatisfy { $0.restSec == 60 })
    }

    @Test("отжимания, другое, снова отжимания — порядок тренировки не меняется")
    func again() {
        let q = plan([item("push", 40, sets: 2), item("pull", 10), item("push", 20, sets: 2, n: 1)], "SETS_REPS")
        #expect(q.map(\.exerciseId) == ["push", "push", "pull", "push", "push"])
        #expect(setMark(q, at: 3) == RoundMark(kind: .set, number: 1, total: 2))
    }

    @Test("подходы с разным числом: 10, 20, 30, 40, 50 — третий из пяти")
    func ladder() {
        let q = plan([10, 20, 30, 40, 50].enumerated().map { item("dips", $1, n: $0) }, "SETS_REPS")
        #expect(q.map(\.reps) == [10, 20, 30, 40, 50])
        #expect(setMark(q, at: 2) == RoundMark(kind: .set, number: 3, total: 5))
    }

    @Test("добавленное на отдыхе посреди подходов встаёт после всех подходов и один раз")
    func add() {
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 40), 100),
                        ev(3, .planEdited(.add(after: "push", phase: .main, exercise: ExerciseSpec(id: "row", nameRu: "row", exerciseType: "REPS", defaultReps: 8))), 105)], 106)
        #expect(s.plan.map(\.exerciseId) == ["push", "push", "push", "row", "row", "row", "squat", "squat", "squat"])
    }

    @Test("в историю подходы одного упражнения идут одной строкой; то же упражнение позже — другой")
    func lines() {
        let q = plan([item("push", 40, sets: 2), item("pull", 10), item("push", 20, n: 1)], "SETS_REPS")
        let l = q.map { setLines(q)[$0.id] }
        #expect(l[0] == l[1] && l[2] != l[0] && l[3] != l[0] && l[3] != l[2])
        #expect(Set(q.map(\.id)).count == q.count)
        #expect(setLines(plan([item("a", 1)], "CIRCUIT", cycles: 2)).isEmpty)
    }

    @Test("запоминается как сделано: подходы и повторы, лесенка не слипается")
    func remembered() throws {
        let q = plan([item("dips", 10), item("dips", 20, n: 1), item("squat", 100, sets: 3)], "SETS_REPS")
        let e = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 15), 100), ev(3, .finished, 120)]
        let v = try #require(doneVersion(base: q, state: run(q, e, 130), format: "SETS_REPS"))
        #expect(v.items.map(\.reps) == [15, 20, 100] && v.items.map(\.sets) == [1, 1, 3])
        #expect(v.items.allSatisfy { $0.volume == nil } && v.cycles == 1)
    }
}

@Suite("Круговая: большой отдых только после последнего упражнения круга")
struct CircuitRoundsTests {
    /// Как «Круговая Адама Равы»: четыре круга, в каждом свои четыре упражнения, часть повторяется.
    private let own = plan((1...4).flatMap { r in [item("pull", 10, rest: 0, round: r), item("x\(r)", 20, rest: 0, round: r), item("y\(r)", 20, rest: 0, round: r), item("z\(r)", 20, rest: 240, round: r)] },
                           "CIRCUIT", cycles: 4)

    @Test("16 строк — это четыре круга по четыре, и проходятся они один раз")
    func fourRounds() {
        #expect(own.count == 16)
        #expect(own.map(\.setIndex) == [1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4])
        #expect(own.allSatisfy { $0.totalSets == 4 })
        #expect(own.enumerated().filter { $0.element.restSec == 240 }.map(\.offset) == [3, 7, 11])
    }

    @Test("после правок и сохранения круги остаются своими")
    func saved() throws {
        let s = run(own, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 12), 100), ev(3, .finished, 120)], 130)
        let v = try #require(doneVersion(base: own, state: s, format: "CIRCUIT"))
        #expect(v.items.count == 16 && v.cycles == 4 && v.cycleRestSec == 240)
        #expect(v.items.map(\.roundNo) == own.map { Optional($0.setIndex) })
        #expect(v.items[0].reps == 12)
    }

    @Test("обычная круговая повторяет весь список")
    func plain() {
        let p = plan([item("a", 40, rest: 30), item("b", 10, rest: 30)], "CIRCUIT", cycles: 4)
        #expect(p.map(\.setIndex) == [1, 1, 2, 2, 3, 3, 4, 4])
        #expect(p.map(\.restSec) == [30, 240, 30, 240, 30, 240, 30, 0])
    }

    @Test("сделал 35 вместо 40 — в следующем круге стоит 35")
    func carried() {
        let p = plan([item("a", 40, rest: 30), item("b", 10, rest: 30)], "CIRCUIT", cycles: 3)
        #expect(run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 35), 100)], 101).plan[2...].map(\.reps) == [35, 10, 35, 10])
    }

    @Test("круги на подходы и обратно по ходу")
    func switching() {
        let p = plan([item("a", 40, rest: 30), item("b", 10, rest: 30)], "CIRCUIT", cycles: 3)
        let start = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 40), 100), ev(3, .planEdited(.setBySets(true)), 105)]
        let sets = run(p, start, 106)
        #expect(sets.plan.map(\.exerciseId) == ["a", "a", "a", "b", "b", "b"])
        #expect(setMark(sets.plan, at: 1) == RoundMark(kind: .set, number: 2, total: 3))
        #expect(sets.plan[1...].allSatisfy { $0.restSec == 30 })
        let back = run(p, start + [ev(4, .planEdited(.setBySets(false)), 107)], 108)
        #expect(back.plan.map(\.exerciseId).sorted() == ["a", "a", "a", "b", "b", "b"])
        #expect(back.plan.allSatisfy { !$0.bySets })
    }
}

@Suite("Круги строк после перестановки")
struct SettleRoundsTests {
    @Test("переставили, удалили, добавили")
    func settle() {
        #expect(settleRounds([1, 1, 2, 2]) == [1, 1, 2, 2])
        #expect(settleRounds([1, 2, 1, 2]) == [1, 1, 1, 2])   // строку второго круга подняли в первый
        #expect(settleRounds([1, 1, 3, 3]) == [1, 1, 2, 2])   // второй круг удалили целиком
        #expect(settleRounds([2, 1, 1, 2]) == [1, 1, 1, 2])
        #expect(settleRounds([1, 1]) == [nil, nil])
        #expect(settleRounds([nil, nil]) == [nil, nil])
        // круг из одного упражнения остаётся кругом
        #expect(settleRounds([1, 2, 3]) == [1, 2, 3])
    }
}
