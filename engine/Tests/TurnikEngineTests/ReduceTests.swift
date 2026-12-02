import Testing
import Foundation
@testable import TurnikEngine

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

private func plan(_ n: Int = 3) -> [PlanStep] {
    (0..<n).map { PlanStep(id: "s\($0)", name: "Шаг \($0)", type: .reps, reps: 10) }
}

private func ev(_ seq: Int, _ kind: EventKind, _ s: Double = 0, id: UUID = UUID()) -> Event {
    Event(id: id, seq: seq, at: at(s), kind: kind)
}

@Suite("Состояние тренировки = reduce(план, журнал, время)")
struct ReduceTests {
    @Test("пустой журнал — тренировка не начата")
    func emptyJournalIsIdle() {
        let s = reduce(plan: plan(), events: [], now: at(0))
        #expect(s.status == .idle)
    }

    @Test("started запускает первый шаг")
    func startedRuns() {
        let s = reduce(plan: plan(), events: [ev(1, .started)], now: at(5))
        #expect(s.status == .running)
        #expect(s.stepIndex == 0)
    }

    @Test("paused → resumed возвращает в running; время паузы копится")
    func pauseAccumulates() {
        let log = [ev(1, .started, 0), ev(2, .paused, 10), ev(3, .resumed, 40)]
        let s = reduce(plan: plan(), events: log, now: at(50))
        #expect(s.status == .running)
        #expect(s.pausedTotal == 30)
        #expect(s.activeElapsed == 20)   // 50 с на часах минус 30 с паузы
    }

    @Test("на паузе чистое время не идёт")
    func activeTimeStopsWhilePaused() {
        let log = [ev(1, .started, 0), ev(2, .paused, 10)]
        let s = reduce(plan: plan(), events: log, now: at(100))
        #expect(s.status == .paused)
        #expect(s.activeElapsed == 10)
    }

    @Test("stepCompleted двигает на следующий шаг")
    func stepCompletedAdvances() {
        let log = [ev(1, .started), ev(2, .stepCompleted(reps: 10), 20)]
        let s = reduce(plan: plan(), events: log, now: at(21))
        #expect(s.stepIndex == 1)
        #expect(s.completedSteps == 1)
    }

    @Test("повтор события с тем же id игнорируется")
    func duplicateIgnored() {
        let id = UUID()
        let log = [ev(1, .started), ev(2, .stepCompleted(reps: 10), 20, id: id), ev(2, .stepCompleted(reps: 10), 20, id: id)]
        let s = reduce(plan: plan(), events: log, now: at(21))
        #expect(s.stepIndex == 1)
    }

    @Test("события применяются по seq, а не по порядку прихода")
    func orderedBySeq() {
        let log = [ev(2, .stepCompleted(reps: 10), 20), ev(1, .started)]
        let s = reduce(plan: plan(), events: log, now: at(21))
        #expect(s.status == .running)
        #expect(s.stepIndex == 1)
    }

    @Test("discarded — терминальное: после него события не принимаются")
    func discardedIsTerminal() {
        let log = [ev(1, .started), ev(2, .discarded), ev(3, .resumed), ev(4, .stepCompleted(reps: 1))]
        let s = reduce(plan: plan(), events: log, now: at(1))
        #expect(s.status == .discarded)
        #expect(s.stepIndex == 0)
    }

    @Test("finished — терминальное: после него события не принимаются")
    func finishedIsTerminal() {
        let log = [ev(1, .started), ev(2, .finished), ev(3, .paused)]
        let s = reduce(plan: plan(), events: log, now: at(1))
        #expect(s.status == .finished)
    }

    @Test("discarded на паузе тоже закрывает (T-01: пауза + выйти без записи)")
    func discardWhilePaused() {
        let log = [ev(1, .started), ev(2, .paused, 5), ev(3, .discarded, 6)]
        let s = reduce(plan: plan(), events: log, now: at(60))
        #expect(s.status == .discarded)
    }

    @Test("И-1: сеанс HealthKit нужен только пока running или paused")
    func healthSessionInvariant() {
        func needs(_ k: [EventKind]) -> Bool {
            let log = k.enumerated().map { ev($0.offset + 1, $0.element) }
            return reduce(plan: plan(), events: log, now: at(1)).needsHealthSession
        }
        #expect(needs([]) == false)
        #expect(needs([.started]) == true)
        #expect(needs([.started, .paused]) == true)
        #expect(needs([.started, .finished]) == false)
        #expect(needs([.started, .paused, .discarded]) == false)
    }

    @Test("И-5: «Готово» закрывает итог только после finished")
    func summaryDismissedOnlyAfterFinished() {
        let early = reduce(plan: plan(), events: [ev(1, .started), ev(2, .summaryDismissed)], now: at(1))
        #expect(early.status == .running)
        let ok = reduce(plan: plan(), events: [ev(1, .started), ev(2, .finished), ev(3, .summaryDismissed)], now: at(1))
        #expect(ok.status == .closed)
        #expect(ok.showsSummary == false)
        let shown = reduce(plan: plan(), events: [ev(1, .started), ev(2, .finished)], now: at(1))
        #expect(shown.showsSummary == true)
    }

    @Test("выход без записи не показывает итог")
    func discardHasNoSummary() {
        let s = reduce(plan: plan(), events: [ev(1, .started), ev(2, .discarded)], now: at(1))
        #expect(s.showsSummary == false)
    }
}
