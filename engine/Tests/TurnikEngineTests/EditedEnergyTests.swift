import Testing
@testable import TurnikEngine

@Suite struct EditedEnergyTests {
    private let me = BodyProfile(kg: 80, age: 35)
    private func ex(_ n: String, _ a: [Int], time: Bool = false, kg: [Double] = []) -> DoneExercise { DoneExercise(name: n, isTime: time, amounts: a, weights: kg) }
    private func edit(_ b: [DoneExercise], _ a: [DoneExercise], _ s: Int = 1200, _ s2: Int = 1200, recorded: Int? = 200) -> Int {
        me.kcalAfterEdit(recorded: recorded, before: b, after: a, secondsBefore: s, secondsAfter: s2)
    }

    @Test func nothingChanged() { #expect(edit([ex("Подтягивания", [10, 8])], [ex("Подтягивания", [10, 8])]) == 200) }
    @Test func moreAndLess() {
        let was = [ex("Подтягивания", [10, 10])]
        #expect(edit(was, [ex("Подтягивания", [50, 50])]) > 200)
        #expect(edit(was, [ex("Подтягивания", [1])]) < 200)
        #expect(edit(was, []) < 200)
    }
    @Test func replacedAndWeighted() {
        #expect(edit([ex("Отжимания", [50])], [ex("Подтягивания", [50])]) > 200)
        #expect(edit([ex("Приседания", [40])], [ex("Приседания", [40], kg: [40])]) > 200)
    }
    @Test func timedAndLonger() {
        #expect(edit([ex("Планка", [60], time: true)], [ex("Планка", [600], time: true)]) > 200)
        #expect(edit([], [], 1200, 2400) > 200)
    }
    /// Добавил и убрал обратно — то же число; ниже нуля не уходит; записи не было — считается заново.
    @Test func edges() {
        #expect(edit([ex("Отжимания", [9000])], [], recorded: 5) == 0)
        #expect(edit([], [ex("Отжимания", [50])], recorded: nil) > 0)
    }
}
