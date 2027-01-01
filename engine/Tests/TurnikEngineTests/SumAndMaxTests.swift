import Foundation
import Testing
@testable import TurnikEngine

private func sum(_ goals: [(String, Int)]) -> [PlanStep] {
    buildPlan(PlanInput(main: goals.map { PlanItem(id: $0.0, sets: 1, targetReps: $0.1, exercise: ExerciseSpec(id: "ex-\($0.0)", nameRu: $0.0, exerciseType: "REPS")) },
                        cycles: 1, cycleRestSec: 0, format: "VOLUME"))
}
private func start(_ goals: [(String, Int)]) -> Timeline {
    var t = Timeline(plan: sum(goals), options: RunOptions())
    t.enterStep(0, at: 0); t.advance(to: 10)
    return t
}
private extension Timeline {
    /// Подход: записали и нажали «Начать подход».
    mutating func set(_ reps: Int, at t: TimeInterval) { _ = completeManually(at: t, reps: reps); if phase == .rest { skipWait(at: t + 1) } }
    func total(_ id: String) -> Int { results.filter { $0.id == plan.first { $0.exerciseId == "ex-\(id)" }!.id }.reduce(0) { $0 + $1.reps } }
    func stepId(_ id: String) -> String { plan.first { $0.exerciseId == "ex-\(id)" }!.id }
    var now: String { plan.indices.contains(step) ? plan[step].name : "" }
}

@Suite("«Сумма»: переход между упражнениями")
struct SumSwitchTests {
    @Test("ушёл к приседаниям, вернулся — счёт у каждого свой") func thereAndBack() {
        var t = start([("push", 100), ("squat", 100)])
        t.set(40, at: 20)
        t.apply(.goTo(stepId: t.stepId("squat")), at: 30)
        #expect(t.now == "squat" && t.phase == .exercise)
        t.set(30, at: 40)
        t.apply(.goTo(stepId: t.stepId("push")), at: 50)
        #expect(t.now == "push")
        t.set(60, at: 60)
        #expect(t.total("push") == 100 && t.total("squat") == 30 && t.now == "squat")
    }

    @Test("набрал второе — дальше отложенное первое, потом конец") func returnsToUnfinished() {
        var t = start([("push", 100), ("squat", 50)])
        t.apply(.goTo(stepId: t.stepId("squat")), at: 20)
        _ = t.completeManually(at: 30, reps: 50)
        #expect(t.phase == .rest && t.now == "push" && t.repeating)
        t.skipWait(at: 40)
        #expect(t.now == "push" && t.phase == .exercise)
        t.set(100, at: 50)
        #expect(t.phase == .done)
    }

    @Test("переход на отдыхе отдых не обрывает") func duringRest() {
        var t = start([("push", 100), ("squat", 100)])
        _ = t.completeManually(at: 20, reps: 40)
        t.apply(.goTo(stepId: t.stepId("squat")), at: 25)
        #expect(t.phase == .rest && t.phaseStart == 20)
        t.skipWait(at: 30)
        #expect(t.now == "squat" && t.phase == .exercise)
    }

    @Test("к набранному и пропущенному не переходят") func closedStays() {
        var t = start([("push", 10), ("squat", 100), ("dip", 100)])
        t.set(10, at: 20)
        t.apply(.goTo(stepId: t.stepId("push")), at: 30)
        #expect(t.now == "squat")
        t.skip(at: 40, reps: 5)
        #expect(t.now == "squat" || t.now == "dip")
        t.skipWait(at: 41)
        #expect(t.now == "dip")
        t.apply(.goTo(stepId: t.stepId("squat")), at: 50)
        #expect(t.now == "dip")
        t.set(100, at: 60)
        #expect(t.phase == .done)
    }

    @Test("сделал больше остатка — записано всё") func over() {
        var t = start([("push", 1000)])
        t.set(980, at: 20); t.set(30, at: 30)
        #expect(t.total("push") == 1010 && t.phase == .done)
    }

    @Test("заминка начинается, только когда набрано всё") func cooldownLast() {
        var plan = sum([("push", 50), ("squat", 50)])
        var cool = plan[0]; cool.id = "cool"; cool.phase = .cooldown; cool.isSum = false; cool.type = .time; cool.duration = 30; cool.targetReps = nil
        plan.append(cool)
        var t = Timeline(plan: plan, options: RunOptions())
        t.enterStep(0, at: 0); t.advance(to: 10)
        t.apply(.goTo(stepId: t.stepId("squat")), at: 11)
        _ = t.completeManually(at: 20, reps: 50)
        #expect(t.phase == .rest && t.now == "push")
        t.skipWait(at: 21); _ = t.completeManually(at: 30, reps: 50)
        #expect(t.phase == .intro && t.plan[t.step].phase == .cooldown)
    }
}

@Suite("На максимум: голос в планке")
struct MaxVoiceTests {
    @Test("каждые 30 секунд, бег молчит") func plank() {
        var s = sum([("plank", 1)])[0]; s.isSum = false; s.type = .time; s.targetReps = nil
        s.goToMax()
        #expect(Voice.elapsed(s, seconds: 30) == ["num/30.m4a", "unit/sekund.m4a"])
        #expect(Voice.elapsed(s, seconds: 120) == ["num/100.m4a", "num/20.m4a", "unit/sekund.m4a"])
        #expect(Voice.elapsed(s, seconds: 0).isEmpty && Voice.elapsed(s, seconds: 45).isEmpty)
        s.toMax = false
        #expect(Voice.elapsed(s, seconds: 30).isEmpty)
    }

    @Test("планка на время: в середине — сколько осталось") func halfway() {
        var s = sum([("plank", 1)])[0]; s.isSum = false; s.type = .time; s.targetReps = nil; s.duration = 60
        #expect(Voice.halfway(s, total: 60, remaining: 30) == ["num/30.m4a", "unit/sekund.m4a"])
        #expect(Voice.halfway(s, total: 45, remaining: 22) == ["numsec/22.m4a", "unit/sekundy.m4a"])
        #expect(Voice.halfway(s, total: 60, remaining: 29).isEmpty && Voice.halfway(s, total: 20, remaining: 10).isEmpty)
    }
}
