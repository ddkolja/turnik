import Testing
import Foundation
@testable import TurnikEngine

private func item(_ id: String, sets: Int? = nil) -> PlanItem {
    PlanItem(id: id, reps: 10, restSec: 30, sets: sets, exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: "REPS"))
}
private func names(_ i: PlanInput) -> [String] { buildPlan(i).map(\.name) }

@Suite("Круговая и по подходам (T-26)")
struct FormatOrderTests {
    private func input(_ format: String, cycles: Int, sets: Int? = nil) -> PlanInput {
        var p = PlanInput(main: [item("a", sets: sets), item("b", sets: sets)], cycles: cycles, cycleRestSec: 90, restBetweenExerciseSec: 30)
        p.format = format
        return p
    }
    private func switched(_ p: PlanInput, to f: String) throws -> PlanInput {
        try JSONDecoder().decode(PlanInput.self, from: reformatPlan(try JSONEncoder().encode(p), to: f))
    }

    @Test("круговая: все упражнения, потом снова круг")
    func circuit() { #expect(names(input("CIRCUIT", cycles: 3)) == ["a", "b", "a", "b", "a", "b"]) }

    @Test("по подходам: все подходы одного, потом следующее")
    func sets() {
        #expect(names(input("SETS_REPS", cycles: 1, sets: 3)) == ["a", "a", "a", "b", "b", "b"])
        #expect(names(input("SETS_REPS", cycles: 3)) == ["a", "a", "a", "b", "b", "b"])
        #expect(buildPlan(input("SETS_REPS", cycles: 3)).allSatisfy { $0.restSec == 30 && $0.targetReps == nil })
    }

    @Test("смена формата перед стартом в обе стороны")
    func switching() throws {
        #expect(try names(switched(input("CIRCUIT", cycles: 3), to: "SETS_REPS")) == ["a", "a", "a", "b", "b", "b"])
        #expect(try names(switched(input("SETS_REPS", cycles: 1, sets: 3), to: "CIRCUIT")) == ["a", "b", "a", "b", "a", "b"])
    }
}
