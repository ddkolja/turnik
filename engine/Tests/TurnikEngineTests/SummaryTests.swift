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
}
