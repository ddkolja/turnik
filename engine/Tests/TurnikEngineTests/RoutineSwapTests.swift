import Testing
import Foundation
@testable import TurnikEngine

private func item(_ id: String, type: String = "TIME") -> PlanItem {
    PlanItem(id: "i-\(id)", reps: type == "REPS" ? 10 : nil, durationSec: type == "TIME" ? 20 : nil,
             exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: type))
}

@Suite("Смена разминки и заминки по ходу (P-060, P-061)")
struct RoutineSwapTests {
    private func timeline() -> Timeline {
        let plan = buildPlan(PlanInput(main: [item("pull", type: "REPS")], cycles: 1, cycleRestSec: 60,
                                       warmupItems: [item("w1"), item("w2"), item("w3")], cooldownItems: [item("c1")]))
        var t = Timeline(plan: plan, options: RunOptions())
        t.enterStep(0, at: 0)
        return t
    }
    private func ids(_ t: Timeline) -> [String] { t.plan.map(\.exerciseId) }

    @Test("новая разминка начинается заново с отсчётом, прежние отметки разминки сняты")
    func warmup() {
        var t = timeline()
        t.advance(to: 26)                                   // 5 с заставка + w1, идёт w2
        #expect(t.results.count == 1)
        t.apply(.setRoutine(phase: .warmup, items: [item("n1")]), at: 30)
        #expect(ids(t) == ["n1", "pull", "c1"])
        #expect(t.step == 0 && t.phase == .intro)
        #expect(t.results.isEmpty && t.log.isEmpty)
    }

    @Test("заминку меняют заранее — идущее не трогается")
    func cooldownAhead() {
        var t = timeline()
        t.advance(to: 10)
        t.apply(.setRoutine(phase: .cooldown, items: [item("z1"), item("z2")]), at: 10)
        #expect(ids(t) == ["w1", "w2", "w3", "pull", "z1", "z2"])
        #expect(t.step == 0 && t.phase == .exercise)
    }

    @Test("после начала основной разминку уже не меняют")
    func warmupLate() {
        var t = timeline()
        t.advance(to: 200)
        #expect(t.plan[t.step].exerciseId == "pull")
        let before = ids(t)
        t.apply(.setRoutine(phase: .warmup, items: [item("n1")]), at: 200)
        #expect(ids(t) == before)
    }

    @Test("в идущей заминке: начинается заново, отметки основной части на месте")
    func cooldownNow() {
        var t = timeline()
        t.advance(to: 200)
        _ = t.completeManually(at: 200, reps: 10)
        t.skipWait(at: 201)
        #expect(t.plan[t.step].exerciseId == "c1")
        t.apply(.setRoutine(phase: .cooldown, items: [item("z1")]), at: 205)
        #expect(ids(t).last == "z1")
        #expect(t.plan[t.step].exerciseId == "z1" && t.phase == .intro)
        #expect(t.results.filter { $0.phase == .main }.count == 1)
    }

    @Test("основную часть этой правкой не заменить; правка переживает журнал")
    func guardsAndCodable() throws {
        var t = timeline()
        let before = ids(t)
        t.apply(.setRoutine(phase: .main, items: [item("x")]), at: 1)
        #expect(ids(t) == before)
        let e = PlanEdit.setRoutine(phase: .cooldown, items: [item("z1")])
        #expect(try JSONDecoder().decode(PlanEdit.self, from: JSONEncoder().encode(e)) == e)
    }
}
