import Testing
import Foundation
@testable import TurnikEngine

// «Назад», правка и удаление записанных подходов, правка повторов шага вперёд — как в старом плеере на паузе и на отдыхе.

private let t0 = Date(timeIntervalSince1970: 3_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private func repsStep(_ id: String, reps: Int = 10, rest: Int = 0) -> PlanStep {
    PlanStep(id: id, name: id, type: .reps, reps: reps, restSec: rest)
}
private func run(_ plan: [PlanStep], _ events: [Event], now: Double) -> WorkoutState {
    reduce(plan: plan, events: events, now: at(now))
}
private let plan2 = [repsStep("a", rest: 60), repsStep("b")]
/// Старт, пропуск заставки, «сделал» первое упражнение (12 повторов) → отдых.
private let afterA = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 12), 5)]

@Suite("Назад")
struct BackTests {
    @Test("с отдыха — обратно в только что сделанное упражнение, результат снимается")
    func fromRest() {
        let s = run(plan2, afterA + [ev(4, .stepBack, 8)], now: 8)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0)
        #expect(s.results.isEmpty); #expect(s.completedSteps == 0)
    }

    @Test("из следующего упражнения — в предыдущее")
    func fromNextExercise() {
        let evs = afterA + [ev(4, .phaseSkipped, 6), ev(5, .stepBack, 7)]
        let s = run(plan2, evs, now: 7)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0); #expect(s.results.isEmpty)
    }

    @Test("в самом начале назад идти некуда")
    func atStart() {
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepBack, 2)]
        let s = run(plan2, evs, now: 2)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0)
    }

    @Test("на паузе тоже работает и время не идёт")
    func paused() {
        let evs = afterA + [ev(4, .paused, 6), ev(5, .stepBack, 9)]
        let s = run(plan2, evs, now: 20)
        #expect(s.status == .paused); #expect(s.phase == .exercise); #expect(s.stepIndex == 0); #expect(s.results.isEmpty)
    }

    @Test("повтор события не откатывает дважды")
    func idempotent() {
        let back = ev(5, .stepBack, 7)
        let evs = afterA + [ev(4, .phaseSkipped, 6), back, back]
        let s = run(plan2, evs, now: 7)
        #expect(s.stepIndex == 0)
    }

    @Test("накопительная цель: повторы откатываются вместе с результатом")
    func accumRollback() {
        var a = repsStep("a"); a.targetReps = 30
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 12), 5), ev(4, .stepBack, 6)]
        let s = run([a], evs, now: 6)
        #expect(s.targetDone == 0); #expect(s.results.isEmpty)
    }
}

@Suite("Правка записанного")
struct ResultEditTests {
    @Test("правка повторов записанного подхода")
    func edit() {
        let s = run(plan2, afterA + [ev(4, .resultEdited(index: 0, reps: 15), 8)], now: 8)
        #expect(s.results.map(\.reps) == [15])
        #expect(s.phase == .rest)   // ход тренировки не меняется
    }

    @Test("удаление записанного подхода")
    func remove() {
        let s = run(plan2, afterA + [ev(4, .resultRemoved(index: 0), 8)], now: 8)
        #expect(s.results.isEmpty)
        #expect(s.phase == .rest)
    }

    @Test("несуществующий номер игнорируется")
    func badIndex() {
        let s = run(plan2, afterA + [ev(4, .resultEdited(index: 7, reps: 15), 8), ev(5, .resultRemoved(index: -1), 8)], now: 8)
        #expect(s.results.map(\.reps) == [12])
    }

    @Test("работает на паузе")
    func onPause() {
        let s = run(plan2, afterA + [ev(4, .paused, 6), ev(5, .resultEdited(index: 0, reps: 9), 7)], now: 9)
        #expect(s.results.map(\.reps) == [9])
    }

    @Test("итог считает исправленные повторы")
    func summary() {
        let s = run(plan2, afterA + [ev(4, .resultEdited(index: 0, reps: 20), 8)], now: 8)
        #expect(s.summary.main.first?.reps == 20)
    }

    @Test("повтор события не искажает накопительную цель")
    func accumEdit() {
        var a = repsStep("a"); a.targetReps = 30
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 12), 5), ev(4, .resultEdited(index: 0, reps: 20), 6)]
        #expect(run([a], evs, now: 6).targetDone == 20)
    }
}

@Suite("Повторы следующего шага")
struct PlannedRepsTests {
    @Test("на отдыхе меняем повторы следующего упражнения")
    func setNext() {
        let s = run(plan2, afterA + [ev(4, .plannedRepsSet(step: 1, reps: 20), 8)], now: 8)
        #expect(s.repsOverrides[1] == 20)
        #expect(s.phase == .rest)
    }

    @Test("«сделал» без числа записывает выставленные повторы")
    func usedAsDefault() {
        let evs = afterA + [ev(4, .plannedRepsSet(step: 1, reps: 20), 8), ev(5, .phaseSkipped, 9), ev(6, .phaseSkipped, 10),
                            ev(7, .stepCompleted(reps: 0), 12)]
        let s = run(plan2, evs, now: 12)
        #expect(s.results.map(\.reps) == [12, 20])
    }

    @Test("прошедший шаг не правится")
    func pastStep() {
        let s = run(plan2, afterA + [ev(4, .plannedRepsSet(step: 0, reps: 99), 8)], now: 8)
        #expect(s.repsOverrides[0] == nil)
    }

    @Test("нелепое число отвергается")
    func nonsense() {
        let s = run(plan2, afterA + [ev(4, .plannedRepsSet(step: 1, reps: 0), 8), ev(5, .plannedRepsSet(step: 9, reps: 5), 8)], now: 8)
        #expect(s.repsOverrides.isEmpty)
    }
}

@Suite("Журнал новых событий")
struct EditJournalTests {
    @Test("записываются и читаются обратно")
    func roundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("edit-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let kinds: [EventKind] = [.stepBack, .resultEdited(index: 3, reps: 14), .resultRemoved(index: 2), .plannedRepsSet(step: 5, reps: 18)]
        let j = try Journal(url: url)
        for (i, k) in kinds.enumerated() { try j.append(ev(i + 1, k, Double(i))) }
        let back = try Journal(url: url)
        #expect(back.events.map(\.kind) == kinds)
    }
}
