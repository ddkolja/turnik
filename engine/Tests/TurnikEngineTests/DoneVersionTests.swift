import Testing
import Foundation
@testable import TurnikEngine

@Suite("Тренировка запоминается так, как сделана (А4)")
struct DoneVersionTests {
    private func ex(_ id: String, _ reps: Int, rest: Int = 30) -> PlanItem {
        PlanItem(id: "i-\(id)", reps: reps, restSec: rest, sets: 1, exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: "REPS", defaultReps: 8))
    }
    private func run(_ format: String, _ items: [PlanItem], cycles: Int = 2, _ kinds: [EventKind]) -> (base: [PlanStep], state: WorkoutState) {
        var input = PlanInput(main: items, cycles: cycles, cycleRestSec: 120, format: format); input.cycleRestExact = true
        let base = buildPlan(input), w = UUID(), t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let events = ([.started] + kinds + [.finished]).enumerated().map { Event(id: UUID(), seq: $0.offset + 1, at: t0.addingTimeInterval(Double($0.offset) * 20), kind: $0.element, workout: w) }
        return (base, reduce(plan: base, events: events, now: t0.addingTimeInterval(4000)))
    }
    /// Сделать упражнение и пропустить отдых и заставку.
    private func done(_ r: Int) -> [EventKind] { [.phaseSkipped, .stepCompleted(reps: r), .phaseSkipped] }

    @Test("всё как в плане — запоминать нечего")
    func same() {
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], done(15) + done(10) + done(15) + done(10))
        #expect(r.state.results.count == 4)
        #expect(doneVersion(base: r.base, state: r.state, format: "CIRCUIT") == nil)
    }
    @Test("сделал 40 вместо 15; отдых между кругами на месте")
    func more() throws {
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], done(40) + done(10) + done(40) + done(10))
        let v = try #require(doneVersion(base: r.base, state: r.state, format: "CIRCUIT", weights: [0, 16, 0, 16]))
        #expect(v.items.map(\.reps) == [40, 10])
        #expect(v.items[1].weightKg == 16)
        #expect(v.cycles == 2 && v.cycleRestSec == 120 && v.format == nil)
        #expect(v.items[0].restSec == 30)
    }
    @Test("закончил раньше: несделанное не стирается")
    func early() throws {
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], cycles: 3, done(20))
        let v = try #require(doneVersion(base: r.base, state: r.state, format: "CIRCUIT"))
        #expect(v.items.map(\.exerciseId) == ["a", "b"] && v.items.map(\.reps) == [20, 10] && v.cycles == 3)
    }
    @Test("замена, круги и отдых, поменянные по ходу")
    func edits() throws {
        let c = ExerciseSpec(id: "c", nameRu: "c", exerciseType: "REPS", defaultReps: 12)
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], cycles: 3, done(15) + [.planEdited(.replace(exerciseId: "b", phase: .main, with: c)), .planEdited(.setRounds(2)),
            .planEdited(.globalRest(45)), .planEdited(.setCycleRest(60))] + done(12) + done(15) + done(12))
        let v = try #require(doneVersion(base: r.base, state: r.state, format: "CIRCUIT"))
        #expect(v.items.map(\.exerciseId) == ["a", "c"] && v.items.map(\.reps) == [15, 12])
        #expect(v.cycles == 2 && v.cycleRestSec == 60 && v.items[0].restSec == 45)
    }
    @Test("пропущенное и записанное нулём остаётся с прежним числом")
    func skipped() {
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], cycles: 1, done(15) + [.phaseSkipped, .skipped(reps: 0)])
        #expect(doneVersion(base: r.base, state: r.state, format: "CIRCUIT") == nil)
    }
    @Test("подходы: перевыполнил — новый объём, недобрал — прежний")
    func volume() throws {
        let more = run("SETS_REPS", [ex("a", 100), ex("b", 100)], cycles: 1, [.phaseSkipped, .stepCompleted(reps: 60), .phaseSkipped, .stepCompleted(reps: 80)])
        let v = try #require(doneVersion(base: more.base, state: more.state, format: "SETS_REPS"))
        #expect(v.items.map(\.volume) == [140, 100] && v.format == nil && v.cycleRestSec == nil)
        let less = run("SETS_REPS", [ex("a", 100)], cycles: 1, [.phaseSkipped, .stepCompleted(reps: 30)])
        #expect(doneVersion(base: less.base, state: less.state, format: "SETS_REPS") == nil)
    }
    @Test("сменил круги на подходы — вид запомнился")
    func toSets() throws {
        let r = run("CIRCUIT", [ex("a", 15), ex("b", 10)], done(15) + [.planEdited(.setBySets(true))])
        let v = try #require(doneVersion(base: r.base, state: r.state, format: "CIRCUIT"))
        #expect(v.format == "SETS_REPS" && v.items.map(\.reps) == [15, 10] && v.items.map(\.sets) == [2, 2])
    }
}
