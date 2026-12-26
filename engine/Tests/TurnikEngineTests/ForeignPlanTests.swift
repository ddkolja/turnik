import Testing
import Foundation
@testable import TurnikEngine

/// Часы при запуске получают из контекста телефона план прошлой тренировки (T-54).
@Suite("Чужой план не трогает свою тренировку")
struct ForeignPlanTests {
    private let mine = [PlanStep(id: "w1", name: "Разминка", type: .reps, phase: .warmup), PlanStep(id: "m1", name: "Присед", type: .reps, phase: .main)]
    private let other = [PlanStep(id: "x1", name: "Подтягивания", type: .reps, phase: .main), PlanStep(id: "x2", name: "Отжимания", type: .reps, phase: .main)]
    private func journal() throws -> Journal { try Journal(url: FileManager.default.temporaryDirectory.appendingPathComponent("f-\(UUID()).jsonl")) }

    @Test("идёт, на паузе или на итоге — план телефона ждёт")
    func held() throws {
        let s = Session(plan: mine, journal: try journal())
        #expect(s.acceptsNow(other, startedHere: true))
        try s.perform(.started)
        #expect(!s.acceptsNow(other, startedHere: true))
        try s.perform(.paused)
        #expect(!s.acceptsNow(other, startedHere: false))
        try s.perform(.finished)
        #expect(!s.acceptsNow(other, startedHere: true))
        try s.perform(.summaryDismissed)
        #expect(s.acceptsNow(other, startedHere: true))
    }

    @Test("журнал своей тренировки по чужому плану не считается своим: такой итог не отправляют")
    func notFits() throws {
        let j = try journal()
        let s = Session(plan: mine, journal: j)
        try s.perform(.started); try s.perform(.stepCompleted(reps: 1)); try s.perform(.finished)
        #expect(s.planFits)
        let wrong = Session(plan: other, journal: j)
        #expect(!wrong.planFits)
        #expect(wrong.acceptsNow(mine, startedHere: true))
    }

    @Test("сосед прислал правленый план той же тренировки: берём, если начата у него")
    func samePlan() throws {
        let s = Session(plan: mine, journal: try journal())
        try s.perform(.started)
        #expect(s.acceptsNow(mine, startedHere: false))
        #expect(!s.acceptsNow(mine, startedHere: true))
    }
}
