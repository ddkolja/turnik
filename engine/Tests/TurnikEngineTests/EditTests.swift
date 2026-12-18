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
    private func reps(_ s: WorkoutState) -> [Int] { s.results.map(\.reps) }

    @Test("с отдыха — в только что сделанное; запись остаётся, число перед глазами")
    func fromRest() {
        let s = run(plan2, afterA + [ev(4, .stepBack, 8)], now: 8)
        #expect(s.phase == .exercise && s.stepIndex == 0)
        #expect(reps(s) == [12] && s.completedSteps == 1)
        #expect(s.revisit?.reps == 12)
    }

    @Test("«сделано» после «назад» исправляет ту же запись, а не добавляет вторую")
    func correct() {
        let s = run(plan2, afterA + [ev(4, .stepBack, 8), ev(5, .stepCompleted(reps: 15), 20)], now: 20)
        #expect(reps(s) == [15] && s.completedSteps == 1 && s.revisit == nil)
        #expect(s.results[0].seconds == 4)          // время подхода прежнее, а не время правки
        #expect(s.phase == .rest && s.stepIndex == 0)
    }

    @Test("отсчёт стоит: упражнение на время само не уходит")
    func frozen() {
        var a = PlanStep(id: "a", name: "a", type: .time, duration: 30, restSec: 10); a.exerciseId = "a"
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 0), 20), ev(4, .stepBack, 22)]
        let s = run([a, repsStep("b")], evs, now: 500)
        #expect(s.phase == .exercise && s.stepIndex == 0 && s.phaseRemaining == nil && s.results.count == 1)
    }

    @Test("из следующего упражнения — в предыдущее, дальше по порядку без потерь")
    func twice() {
        let plan = [repsStep("a"), repsStep("b"), repsStep("c")]
        let two = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 12), 5), ev(4, .stepCompleted(reps: 8), 9),
                   ev(5, .stepBack, 10), ev(6, .stepBack, 11)]
        var s = run(plan, two, now: 11)
        #expect(s.stepIndex == 0 && s.revisit?.reps == 12 && reps(s) == [12, 8])
        s = run(plan, two + [ev(7, .stepCompleted(reps: 11), 12)], now: 12)
        #expect(s.stepIndex == 1 && s.revisit?.reps == 8 && reps(s) == [11, 8])
        s = run(plan, two + [ev(7, .stepCompleted(reps: 11), 12), ev(8, .stepCompleted(reps: 8), 13)], now: 13)
        #expect(s.stepIndex == 2 && s.revisit == nil && reps(s) == [11, 8])
    }

    @Test("закончили, не нажав «сделано», — подход не пропал")
    func finishWhileBack() {
        let s = run(plan2, afterA + [ev(4, .stepBack, 8), ev(5, .finished, 9)], now: 9)
        #expect(s.status == .finished && reps(s) == [12] && s.summary.main.map(\.reps) == [12])
    }

    @Test("в самом начале назад идти некуда")
    func atStart() {
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepBack, 2)]
        let s = run(plan2, evs, now: 2)
        #expect(s.phase == .exercise && s.stepIndex == 0 && s.revisit == nil)
    }

    @Test("на паузе тоже работает и время не идёт")
    func paused() {
        let evs = afterA + [ev(4, .paused, 6), ev(5, .stepBack, 9)]
        let s = run(plan2, evs, now: 20)
        #expect(s.status == .paused && s.phase == .exercise && s.stepIndex == 0 && reps(s) == [12])
    }

    @Test("повтор события не откатывает дважды")
    func idempotent() {
        let back = ev(5, .stepBack, 7)
        let s = run(plan2, afterA + [ev(4, .phaseSkipped, 6), back, back], now: 7)
        #expect(s.stepIndex == 0 && reps(s) == [12])
    }

    @Test("накопительная цель: исправленное число идёт в сумму один раз")
    func accum() {
        var a = repsStep("a"); a.targetReps = 30
        let evs = [ev(1, .started, 0), ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 12), 5), ev(4, .stepBack, 6)]
        #expect(run([a], evs, now: 6).targetDone == 0)       // перед этим подходом было ноль
        let s = run([a], evs + [ev(5, .stepCompleted(reps: 14), 7)], now: 7)
        #expect(s.targetDone == 14 && reps(s) == [14])
    }

    @Test("правка списка на паузе во время «назад» правит ту самую запись")
    func editWhileBack() {
        let s = run(plan2, afterA + [ev(4, .stepBack, 8), ev(5, .resultEdited(index: 0, reps: 20), 9)], now: 9)
        #expect(reps(s) == [20] && s.revisit?.reps == 20)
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

@Suite("Сделать заново")
struct RedoTests {
    private let hang = [PlanStep(id: "h", name: "Передний вис", type: .time, duration: 20, restSec: 10), repsStep("b")]
    private let begin = [ev(1, .started, 0), ev(2, .phaseSkipped, 1)]

    @Test("упражнение на время: вернулись к сделанному и «заново» — запись снята, отсчёт идёт с начала")
    func timedRedo() {
        // Передний вис шёл 20 с сам и записался; потом отдых и «Назад».
        let s = run(hang, begin + [ev(3, .stepBack, 30)] , now: 30)
        // К этому моменту запись есть, отсчёта нет (стоим на записанном).
        #expect(s.revisit != nil && s.phaseRemaining == nil)
        let r = run(hang, begin + [ev(3, .stepBack, 30), ev(4, .restarted, 31)], now: 33)
        #expect(r.revisit == nil)
        #expect(r.phase == .exercise && r.stepIndex == 0)
        #expect(r.phaseRemaining.map { Int($0.rounded()) } == 18)   // 20 с, прошло 2
        #expect(r.results.isEmpty)
        #expect(r.completedSteps == 0)
    }

    @Test("после «заново» упражнение записывается один раз и счётчик не удваивается")
    func recordedOnce() {
        let r = run(hang, begin + [ev(3, .stepBack, 30), ev(4, .restarted, 31), ev(5, .stepCompleted(reps: 0), 45)], now: 45)
        #expect(r.results.count == 1)
        #expect(r.completedSteps == 1)
    }
}
