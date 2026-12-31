import Testing
@testable import TurnikEngine

@Suite("Похожие упражнения при замене")
struct SimilarExerciseTests {
    private func ex(_ id: String, group: String = "CORE", type: String = "TIME", diff: Int = 3, variant: String? = nil, gear: [String] = []) -> SimilarExercise {
        SimilarExercise(id: id, muscle: group, type: type, difficulty: diff, variantGroup: variant, equipment: gear)
    }

    @Test("тот же вариант (подводящее к переднему вису) выше просто той же мышцы")
    func sameVariantFirst() {
        let ref = ex("hang", group: "BACK", diff: 5, variant: "front-lever")
        let tuck = ex("tuck", group: "BACK", diff: 4, variant: "front-lever")
        let row = ex("row", group: "BACK", type: "REPS", diff: 3)
        let ranked = SimilarExercise.rank([row, tuck], like: ref)
        #expect(ranked.map(\.id) == ["tuck", "row"])
    }

    @Test("без снаряда выше, чем со снарядом, при прочих равных")
    func noGearFirst() {
        let ref = ex("a", group: "ABS", diff: 3)
        let withMat = ex("mat", group: "ABS", diff: 3, gear: ["mat"])
        let free = ex("free", group: "ABS", diff: 3)
        #expect(SimilarExercise.rank([withMat, free], like: ref).map(\.id) == ["free", "mat"])
    }

    @Test("другая мышца не считается похожей; само упражнение не предлагается")
    func filtersOut() {
        let ref = ex("a", group: "ABS")
        let other = ex("b", group: "LEGS")
        let same = ex("a", group: "ABS")
        #expect(SimilarExercise.rank([other, same], like: ref).isEmpty)
    }

    @Test("ближе по сложности выше")
    func closerDifficulty() {
        let ref = ex("a", group: "ABS", diff: 4)
        let near = ex("n", group: "ABS", diff: 4), far = ex("f", group: "ABS", diff: 1)
        #expect(SimilarExercise.rank([far, near], like: ref).map(\.id) == ["n", "f"])
    }

    @Test("варианты того же движения выше просто той же мышцы (владелец, 31.12)")
    func sameMovementFirst() {
        func n(_ id: String, _ name: String, diff: Int) -> SimilarExercise {
            SimilarExercise(id: id, muscle: "BACK", type: "REPS", difficulty: diff, variantGroup: nil, equipment: [], name: name)
        }
        let ref = n("a", "Подтягивания широким хватом", diff: 3)
        let row = n("row", "Тяга гантели широким хватом", diff: 3)
        let negative = n("neg", "Негативные подтягивания", diff: 1)
        #expect(SimilarExercise.rank([row, negative], like: ref).map(\.id) == ["neg", "row"])
        // «отжимания» — не «жим», «подъём» сам по себе движения не называет
        #expect(SimilarExercise.movements("Отжимания на брусьях") == ["отжим"])
        #expect(SimilarExercise.movements("Жим штанги лёжа") == ["жим"])
        #expect(SimilarExercise.movements("Подъём ног в висе").isEmpty)
    }
}
