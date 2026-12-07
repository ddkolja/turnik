import Testing
import Foundation
@testable import TurnikEngine

@Suite("Лесенку правка повторов не переписывает (P-214)")
struct LadderRepsTests {
    private func step(_ n: Int, reps: Int) -> PlanStep {
        var s = PlanStep(id: "a\(n)", name: "a", type: .reps, reps: reps, phase: .main)
        s.exerciseId = "a"
        return s
    }
    private func timeline(_ reps: [Int]) -> Timeline {
        var t = Timeline(plan: reps.enumerated().map { step($0.offset, reps: $0.element) }, options: RunOptions())
        t.enterExercise(0, at: 0)
        return t
    }

    @Test("после 12 вместо 10 следующие 20 и 30 остаются своими")
    func ladder() {
        var t = timeline([10, 20, 30])
        _ = t.completeManually(at: 5, reps: 12)
        #expect(t.effective(1).reps == 20)
        #expect(t.effective(2).reps == 30)
    }

    @Test("одинаковые подходы берут новое число, чужие ступени — нет")
    func samePlan() {
        var t = timeline([10, 10, 30])
        _ = t.completeManually(at: 5, reps: 12)
        #expect(t.effective(1).reps == 12)
        #expect(t.effective(2).reps == 30)
    }

    @Test("правка на шаге впереди не трогает соседнюю ступень")
    func planned() {
        var t = timeline([10, 20, 20])
        t.setPlannedReps(step: 1, reps: 25)
        #expect(t.effective(0).reps == 10)
        #expect(t.effective(2).reps == 25)
    }
}
