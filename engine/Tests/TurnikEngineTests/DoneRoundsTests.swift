import Testing
@testable import TurnikEngine

/// Сделанная тренировка по кругам (владелец 28.12.2026): в круге — упражнения и сколько сделано, правится именно этот круг.
@Suite struct DoneRoundsTests {
    private func line(_ id: String, _ reps: [Int], kg: [Double] = [], sec: [Int] = []) -> DoneLine {
        DoneLine(id: id, exerciseId: "ex-" + id, name: id, reps: reps, seconds: sec, weights: kg)
    }
    private func three() -> DoneRounds { DoneRounds([line("pull", [10, 10, 10]), line("push", [20, 20])]) }

    @Test func roundShowsWhatWasDoneInIt() {
        let r = three()
        #expect(r.count == 3)
        #expect(r.lines(in: 0).map(\.id) == ["pull", "push"])
        #expect(r.lines(in: 2).map(\.id) == ["pull"])
    }
    @Test func changesOnlyThatRound() {
        var r = three()
        r.setAmount(12, of: "pull", in: 0)
        #expect(r.all[0].reps == [12, 10, 10])
    }
    @Test func weightCanBeAddedToAnyExerciseInOneRound() {
        var r = three()
        r.setWeight(10, of: "push", in: 1)
        #expect(r.all[1].weights == [0, 10])
    }
    @Test func timedSetKeepsSeconds() {
        var r = DoneRounds([line("plank", [0, 0], sec: [32, 30])])
        #expect(r.all[0].amount(1) == 30)
        r.setAmount(45, of: "plank", in: 1)
        #expect(r.all[0].seconds == [32, 45] && r.all[0].reps == [0, 0])
    }
    @Test func replaceInAllRounds() {
        var r = three()
        r.replace("pull", with: "chin", name: "Обратный", in: nil)
        #expect(r.all[0].exerciseId == "chin" && r.all[0].name == "Обратный" && r.all[0].reps == [10, 10, 10])
    }
    @Test func replaceInOneRoundKeepsTheOthers() {
        var r = three()
        r.replace("pull", with: "chin", name: "Обратный", in: 1)
        #expect(r.lines(in: 0).map(\.name) == ["pull", "push"])
        #expect(r.lines(in: 1).map(\.name) == ["Обратный", "push"])
        #expect(r.lines(in: 1)[0].amount(1) == 10)
        // та же замена в другом круге не плодит строк
        r.replace("pull", with: "chin", name: "Обратный", in: 2)
        #expect(r.all.count == 3 && r.all[1].reps == [0, 10, 10])
    }
    @Test func replaceWhenExerciseWasOnlyInThatRound() {
        var r = DoneRounds([line("a", [0, 5])])
        r.replace("a", with: "b", name: "b", in: 1)
        #expect(r.all.count == 1 && r.all[0].name == "b" && r.all[0].reps == [0, 5])
    }
    @Test func removeFromRoundThenEverywhere() {
        var r = three()
        r.remove("push", from: 1)
        #expect(r.all[1].reps == [20, 0] && r.lines(in: 1).map(\.id) == ["pull"])
        r.remove("push", from: 0)
        #expect(r.all.map(\.id) == ["pull"])
    }
    @Test func addedExerciseBelongsToItsRound() {
        var r = three()
        r.add(id: "new", exerciseId: "dip", name: "Брусья", amount: 8, in: 1)
        #expect(r.all.last?.reps == [0, 8])
        #expect(r.lines(in: 0).map(\.id) == ["pull", "push"])
    }
    @Test func skippedExerciseIsShownAndCanBeMarkedDone() {
        var r = DoneRounds([line("pull", [10, 10]), DoneLine(id: "skip", exerciseId: nil, name: "Пресс", reps: [], seconds: [], weights: [], skipped: true)])
        #expect(r.lines(in: 1).map(\.id) == ["pull", "skip"])
        r.setAmount(15, of: "skip", in: 1)
        #expect(!r.all[1].skipped && r.all[1].reps == [0, 15])
    }
    @Test func orderCanBeChanged() {
        var r = three()
        r.move("push", by: -1)
        #expect(r.all.map(\.id) == ["push", "pull"])
    }
}

/// Пропущенный круг остаётся на своём месте нулём — иначе числа следующих кругов съезжают на него.
@Suite struct RecordedSetsTests {
    private func s(_ reps: Int, skipped: Bool = false) -> RecordedSet { RecordedSet(reps: reps, seconds: skipped ? 0 : 20, kg: skipped ? 0 : 5, skipped: skipped) }
    @Test func skippedRoundKeepsItsPlace() {
        let l = DoneLine.recorded(id: "a", exerciseId: nil, name: "a", sets: [s(0, skipped: true), s(12), s(9)])
        #expect(l.reps == [0, 12, 9] && l.seconds == [0, 20, 20] && l.weights == [0, 5, 5] && !l.skipped)
    }
    @Test func skippedEverywhereIsOneSkippedLine() {
        let l = DoneLine.recorded(id: "a", exerciseId: nil, name: "a", sets: [s(0, skipped: true), s(0, skipped: true)])
        #expect(l.skipped && l.reps.isEmpty && l.seconds.isEmpty && l.weights.isEmpty)
    }
}
