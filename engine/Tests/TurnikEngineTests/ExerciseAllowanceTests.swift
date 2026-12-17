import Testing
import Foundation
@testable import TurnikEngine

// Упражнение на повторы: отсчёт времени подхода виден всегда; переход на отдых — только с «Авто-отдых по таймеру».

private let t0 = Date(timeIntervalSince1970: 5_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let go = ev(1, .started, 0)
private func rstep(_ id: String, reps: Int) -> PlanStep {
    var s = PlanStep(id: id, name: id, type: .reps, reps: reps, restSec: 30, phase: .main, setIndex: 1)
    s.exerciseId = id; return s
}
private func run(_ plan: [PlanStep], _ events: [Event], now: Double, _ o: RunOptions) -> WorkoutState {
    reduce(plan: plan, events: events, now: at(now), options: o)
}

@Suite("Отсчёт подхода на повторах")
struct ExerciseAllowanceTests {
    @Test("без авто-отдыха: отсчёт есть, перехода по таймеру нет")
    func allowanceWithoutAutoRest() {
        let p = [rstep("pullup", reps: 20), rstep("dip", reps: 10)]
        let s = run(p, [go], now: 15, RunOptions(autoRest: false))
        #expect(s.phase == .exercise)
        #expect(s.phaseRemaining == nil)          // по таймеру не переходит
        let allowance = try? #require(s.phaseAllowance)
        #expect((allowance ?? 0) > 0)             // время подхода известно
    }

    @Test("отсчёт уменьшается: через 5 с осталось на 5 меньше")
    func countsDown() {
        let p = [rstep("pullup", reps: 20)]
        let a = run(p, [go], now: 15, RunOptions(autoRest: false))
        let b = run(p, [go], now: 20, RunOptions(autoRest: false))
        #expect(a.phaseAllowance != nil)
        #expect(a.phaseAllowance == b.phaseAllowance)              // полное время то же
        #expect(a.phaseElapsed + 5 == b.phaseElapsed)              // прошло 5 с
    }

    @Test("с авто-отдыхом то же время подхода и переход по таймеру")
    func autoRestSameAllowance() {
        let p = [rstep("pullup", reps: 20), rstep("dip", reps: 10)]
        let off = run(p, [go], now: 15, RunOptions(autoRest: false))
        let on = run(p, [go], now: 15, RunOptions(autoRest: true))
        #expect(off.phaseAllowance == on.phaseAllowance)
        #expect(on.phaseRemaining != nil)
    }
}
