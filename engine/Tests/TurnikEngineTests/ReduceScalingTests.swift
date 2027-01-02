import Testing
import Foundation
@testable import TurnikEngine

/// Замер STABILIZATION 3.1: сколько стоит один пересчёт состояния при росте журнала.
/// Проверяет только то, что пересчёт завершается и даёт согласованный результат; время печатает для журнала.
private let base = Date(timeIntervalSince1970: 1_000_000)

private func steps(_ n: Int) -> [PlanStep] {
    (0..<n).map { PlanStep(id: "s\($0)", name: "Шаг \($0)", type: .reps, reps: 10, restSec: 30) }
}

private func journal(_ events: Int, steps n: Int) -> [Event] {
    var out = [Event(id: UUID(), seq: 1, at: base, kind: .started)]
    var seq = 2
    var step = 0
    while out.count < events - 1 {
        out.append(Event(id: UUID(), seq: seq, at: base.addingTimeInterval(Double(seq)), kind: .stepCompleted(reps: 10)))
        seq += 1
        step = (step + 1) % n
        if out.count < events - 1 && step == 0 {
            out.append(Event(id: UUID(), seq: seq, at: base.addingTimeInterval(Double(seq)), kind: .paused))
            seq += 1
            out.append(Event(id: UUID(), seq: seq, at: base.addingTimeInterval(Double(seq)), kind: .resumed))
            seq += 1
        }
    }
    return out
}

@Suite("Пересчёт состояния при росте журнала")
struct ReduceScalingTests {
    @Test("пересчёт завершается и учитывает все подходы", arguments: [50, 500, 2000])
    func scales(events: Int) {
        let plan = steps(400)
        let log = journal(events, steps: 400)
        let clock = ContinuousClock()
        var state: WorkoutState?
        let elapsed = clock.measure {
            state = reduce(plan: plan, events: log, now: base.addingTimeInterval(Double(events) + 5))
        }
        print("ЗАМЕР reduce событий=\(log.count) время=\(elapsed)")
        #expect(state?.lastSeq == log.last?.seq)
    }
}
