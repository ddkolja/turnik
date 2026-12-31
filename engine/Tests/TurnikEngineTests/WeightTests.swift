import Testing
import Foundation
@testable import TurnikEngine

// Вес снаряда (владелец, 26.12.2026): меняется и на часах, и на телефоне, в запись идёт один и тот же.

private let t0 = Date(timeIntervalSince1970: 4_100_000)
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: t0.addingTimeInterval(s), kind: k) }
private func kg(_ v: Double, _ ex: String = "press") -> EventKind { .planEdited(.setWeight(exerciseId: ex, kg: v)) }
private let plan = buildPlan(PlanInput(main: [
    PlanItem(id: "a", reps: 100, restSec: 60, sets: 1, exercise: ExerciseSpec(id: "press", nameRu: "Жим", exerciseType: "REPS")),
    PlanItem(id: "b", reps: 10, restSec: 60, sets: 1, exercise: ExerciseSpec(id: "row", nameRu: "Тяга", exerciseType: "REPS")),
], cycles: 1, cycleRestSec: 90, format: "SETS_REPS"))
private func run(_ e: [Event], _ now: Double) -> WorkoutState { reduce(plan: plan, events: e, now: t0.addingTimeInterval(now)) }

@Suite("Вес снаряда в журнале")
struct WeightTests {
    @Test("каждый подход помнит вес, который стоял при отметке")
    func perSet() {
        let s = run([ev(1, .started, 0), ev(2, kg(12), 1), ev(3, .stepCompleted(reps: 10), 100), ev(4, kg(14.5), 110),
                     ev(5, .phaseSkipped, 120), ev(6, .stepCompleted(reps: 10), 200)], 201)
        #expect(s.results.map(\.weightKg) == [12, 14.5])
        #expect(s.weights["press"] == 14.5 && s.weights["row"] == nil)
    }

    @Test("вернулись к подходу: вес меняется только у него, возврат и отсчёт не сбиваются")
    func revisit() {
        let base = [ev(1, .started, 0), ev(2, kg(12), 1), ev(3, .stepCompleted(reps: 10), 100), ev(4, .stepBack, 110), ev(5, kg(20), 111)]
        var s = run(base, 112)
        #expect(s.revisit?.weightKg == 20 && s.results.map(\.weightKg) == [20] && s.weights["press"] == 12)
        s = run(base + [ev(6, .stepCompleted(reps: 11), 120), ev(7, .phaseSkipped, 121), ev(8, .stepCompleted(reps: 5), 200)], 201)
        #expect(s.results.map(\.weightKg) == [20, 12] && s.results.map(\.reps) == [11, 5])
    }

    @Test("правка повторов вес не стирает, удаление подхода не сдвигает чужой")
    func editAndRemove() {
        let base = [ev(1, .started, 0), ev(2, kg(12), 1), ev(3, .stepCompleted(reps: 5), 100), ev(4, kg(16), 101), ev(5, .phaseSkipped, 102), ev(6, .stepCompleted(reps: 6), 200)]
        #expect(run(base + [ev(7, .resultEdited(index: 0, reps: 8), 201)], 202).results.map(\.weightKg) == [12, 16])
        #expect(run(base + [ev(7, .resultRemoved(index: 0), 201)], 202).results.map(\.weightKg) == [16])
    }

    @Test("нелепый вес отвергается, правка плана весом не задета")
    func bounds() {
        let s = run([ev(1, .started, 0), ev(2, kg(-3), 1), ev(3, kg(9000), 2), ev(4, kg(.nan), 3)], 4)
        #expect(s.weights.isEmpty && s.plan == run([ev(1, .started, 0)], 4).plan)
    }

    @Test("вес переживает журнал на диске")
    func journal() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("w-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let e = ev(1, kg(12.5), 1)
        try Journal(url: url).append(e)
        #expect(try Journal(url: url).events.map(\.kind) == [e.kind])
    }
}
