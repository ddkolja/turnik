import Testing
import Foundation
@testable import TurnikEngine

private func step(_ id: String, _ phase: PlanStep.Phase, reps: Int = 10) -> PlanStep {
    PlanStep(id: id, name: id, type: .reps, reps: reps, phase: phase)
}
private func ev(_ n: Int, _ t: Double, _ k: EventKind) -> Event {
    Event(id: UUID(), seq: n, at: Date(timeIntervalSince1970: 1000 + t), kind: k)
}

@Suite("Итог тренировки")
struct SummaryTests {
    @Test("в итог идут только основные упражнения, повторения — как отметил человек")
    func mainOnly() {
        let plan = [step("разминка", .warmup, reps: 5), step("подтягивания", .main, reps: 8), step("заминка", .cooldown, reps: 5)]
        // intro разминки 5 с, intro основной 15 с, intro заминки 10 с — отмечаем в упражнении сразу после входа
        let events = [ev(1, 0, .started), ev(2, 6, .stepCompleted(reps: 0)),
                      ev(3, 22, .stepCompleted(reps: 7)),
                      ev(4, 33, .stepCompleted(reps: 0)), ev(5, 34, .finished)]
        let s = reduce(plan: plan, events: events, now: Date(timeIntervalSince1970: 1100))
        #expect(s.status == .finished)
        #expect(s.summary.main.map(\.name) == ["подтягивания"])
        #expect(s.summary.main.map(\.reps) == [7])
        #expect(s.summary.duration == 34)
    }

    @Test("без отметки повторения берутся из плана")
    func plannedReps() {
        let plan = [step("a", .main, reps: 12)]
        let events = [ev(1, 0, .started), ev(2, 16, .stepCompleted(reps: 0)), ev(3, 17, .finished)]
        let s = reduce(plan: plan, events: events, now: Date(timeIntervalSince1970: 1100))
        #expect(s.summary.main.map(\.reps) == [12])
    }

    @Test("подходы одного упражнения складываются в одну строку итога")
    func mergesRepeats() {
        var a = step("a", .main, reps: 10); a.targetReps = 20
        let events = [ev(1, 0, .started), ev(2, 16, .stepCompleted(reps: 8)), ev(3, 80, .stepCompleted(reps: 12)), ev(4, 81, .finished)]
        let s = reduce(plan: [a], events: events, now: Date(timeIntervalSince1970: 1100))
        #expect(s.summary.main.count == 1)
        #expect(s.summary.main[0].reps == 20)
    }

    @Test("время каждого круга: от конца прошлого круга до конца этого, паузы не входят")
    func roundTimes() {
        func s(_ r: Int) -> PlanStep { PlanStep(id: "a", name: "a", type: .reps, reps: 5, phase: .main, setIndex: r, totalSets: 2) }
        let events = [ev(1, 0, .started), ev(2, 16, .stepCompleted(reps: 5)), ev(3, 100, .stepCompleted(reps: 5)), ev(4, 101, .finished)]
        let st = reduce(plan: [s(1), s(2)], events: events, now: Date(timeIntervalSince1970: 1200))
        #expect(st.summary.rounds.count == 2)
        #expect(st.summary.rounds.reduce(0, +) == Int(st.results.last!.endedAt))
        #expect(st.summary.rounds[0] > 0 && st.summary.rounds[1] > 0)
    }

    @Test("один круг — списка кругов нет")
    func singleRound() {
        let events = [ev(1, 0, .started), ev(2, 16, .stepCompleted(reps: 5)), ev(3, 17, .finished)]
        let st = reduce(plan: [step("a", .main)], events: events, now: Date(timeIntervalSince1970: 1100))
        #expect(st.summary.rounds.isEmpty)
    }
}
