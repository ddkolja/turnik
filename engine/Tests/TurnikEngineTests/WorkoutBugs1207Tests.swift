import Testing
import Foundation
@testable import TurnikEngine

private func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("b-\(UUID()).jsonl") }
private final class Clock: @unchecked Sendable { var t = Date(timeIntervalSince1970: 1_000_000) }
private final class Wire: Transport, @unchecked Sendable {
    weak var peer: Session?
    func send(_ m: Message) { try? peer?.receive(m) }
}
private func reps(_ id: String, _ ex: String, _ n: Int, round: Int, phase: PlanStep.Phase = .main, rest: Int = 30) -> PlanStep {
    var s = PlanStep(id: id, name: ex, type: .reps, reps: n, restSec: rest, phase: phase, setIndex: round, totalSets: 3)
    s.exerciseId = ex
    return s
}
private let circle = [reps("a1", "push", 15, round: 1), reps("b1", "pull", 10, round: 1),
                      reps("a2", "push", 15, round: 2), reps("b2", "pull", 10, round: 2),
                      reps("a3", "push", 15, round: 3)]

private func session(_ plan: [PlanStep], _ c: Clock) throws -> Session {
    let s = Session(plan: plan, journal: try Journal(url: tmp()))
    s.now = { c.t }
    return s
}

@Suite("Ошибки тренировки 2026-12-07")
struct WorkoutBugs1207Tests {
    @Test("T-32: после последнего упражнения заминки тренировка завершается сама, временем конца плана")
    func finishesByItself() throws {
        let c = Clock()
        let s = try session([PlanStep(id: "z", name: "заминка", type: .time, duration: 20, phase: .cooldown)], c)
        try s.perform(.started)
        c.t += 100                                  // заставка 10 с + 20 с давно прошли
        try s.tick()
        #expect(s.state().status == .finished)
        #expect(s.state().activeElapsed == 30)
        try s.tick()
        #expect(s.events.filter { $0.kind == .finished }.count == 1)
    }

    @Test("T-32: пока план не кончился, tick ничего не пишет")
    func tickIdle() throws {
        let c = Clock()
        let s = try session(circle, c)
        try s.perform(.started); c.t += 5; try s.tick()
        #expect(s.state().status == .running)
        #expect(s.events.count == 1)
    }

    @Test("T-29: 40 вместо 15 остаётся в следующих кругах, прошлые подходы не переписываются")
    func repsCarry() throws {
        let c = Clock()
        let s = try session(circle, c)
        try s.perform(.started); try s.perform(.phaseSkipped)
        try s.perform(.stepCompleted(reps: 40))
        #expect(s.plan[2].reps == 40 && s.plan[4].reps == 40)
        #expect(s.plan[1].reps == 10)
        try s.perform(.phaseSkipped); try s.perform(.stepCompleted(reps: 10)); try s.perform(.phaseSkipped)
        try s.perform(.stepCompleted(reps: 30))
        #expect(s.plan[4].reps == 30)
        let done: [Int] = s.state().results.map(\.reps)
        #expect(done == [40, 10, 30])
    }

    @Test("T-29: правка во время упражнения действует и на следующие круги, даже до отметки «сделал»")
    func repsSetDuringExercise() throws {
        let c = Clock()
        let s = try session(circle, c)
        try s.perform(.started); try s.perform(.phaseSkipped)
        try s.perform(.plannedRepsSet(step: 0, reps: 40))
        let got: [Int] = [0, 2, 4].map { s.plan[$0].reps }
        #expect(got == [40, 40, 40])
    }

    @Test("T-29: повторы разминки не подменяют повторы основной части")
    func warmupSeparate() throws {
        let c = Clock()
        let s = try session([reps("w", "push", 5, round: 1, phase: .warmup, rest: 0), reps("a1", "push", 15, round: 1)], c)
        try s.perform(.started); try s.perform(.phaseSkipped); try s.perform(.stepCompleted(reps: 5))
        #expect(s.plan[1].reps == 15)
    }

    @Test("T-28: правка повторов на телефоне видна на часах и обратно")
    func repsSync() throws {
        let c = Clock()
        let phone = try session(circle, c), watch = try session(circle, c)
        let a = Wire(), b = Wire(); a.peer = watch; b.peer = phone
        phone.transport = a; watch.transport = b
        try phone.perform(.started); try phone.perform(.phaseSkipped)
        try phone.perform(.plannedRepsSet(step: 0, reps: 22))
        #expect(watch.plan[0].reps == 22)
        try watch.perform(.plannedRepsSet(step: 0, reps: 23))
        #expect(phone.plan[0].reps == 23)
    }

    @Test("T-30: отдых после «сделал» — ручной переход, по таймеру — нет")
    func byHand() throws {
        let c = Clock()
        let s = try session(circle, c)
        try s.perform(.started); try s.perform(.phaseSkipped); try s.perform(.stepCompleted(reps: 15))
        #expect(s.state().phase == .rest && s.state().byHand)
        c.t += 31
        #expect(s.state().phase == .exercise && !s.state().byHand)

        let t = try session([PlanStep(id: "t", name: "t", type: .time, duration: 20, restSec: 30, phase: .main),
                             PlanStep(id: "u", name: "u", type: .time, duration: 20, phase: .main)], c)
        try t.perform(.started); try t.perform(.phaseSkipped); c.t += 21
        #expect(t.state().phase == .rest && !t.state().byHand)
    }

    @Test("T-32: устройство с чужим планом тренировку не завершает")
    func foreignPlanDoesNotFinish() throws {
        let c = Clock()
        let phone = try session(circle, c)
        let watch = try session([PlanStep(id: "old", name: "old", type: .time, duration: 5, phase: .cooldown)], c)
        let a = Wire(); a.peer = watch; phone.transport = a
        try phone.perform(.started)
        c.t += 600
        try watch.tick()
        #expect(watch.events.count == 1)
    }
}
