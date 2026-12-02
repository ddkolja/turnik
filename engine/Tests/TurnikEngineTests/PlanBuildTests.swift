import Testing
import Foundation
@testable import TurnikEngine

// Характеризующие тесты: эталон снят запуском настоящего `src/lib/sessionPlan.ts`
// (Fixtures/session_plan_golden.json). Новая сборка обязана давать то же, шаг в шаг.

struct GoldenStep: Decodable {
    let id: String, name: String, type: String, duration: Int, reps: Int, restSec: Int
    let phase: String, setIndex: Int, totalSets: Int
    let side: String?, setNo: Int?, setsTotal: Int?
    let countUp: Bool, amrap: Bool, noPlannedReps: Bool, perSide: Bool
    let exerciseId: String
}
struct GoldenWatch: Decodable {
    let name: String, phase: String, round: Int, totalRounds: Int
    let isTime: Bool, seconds: Int, reps: Int, restSec: Int, openEnded: Bool
}
struct GoldenMax: Decodable { let reps: Int, openEnded: Bool }
struct GoldenCase: Decodable {
    let input: PlanInput
    let steps: [GoldenStep]
    let override30: [Int]
    let watch: [GoldenWatch]
    let watchMax: [GoldenMax]
}

private func loadGolden() throws -> [String: GoldenCase] {
    let url = try #require(Bundle.module.url(forResource: "session_plan_golden", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode([String: GoldenCase].self, from: Data(contentsOf: url))
}

private let names = ["circuit_2x3", "sets_3", "per_side_reps_each", "per_side_time", "warmup_cooldown_dedup",
                     "rest_fixed_zero", "default_rest_between", "muscle_up_first", "run_count_up", "amrap_no_reps"]

@Suite("Сборка плана совпадает с sessionPlan.ts")
struct PlanBuildTests {
    @Test("набор эталонов полный", arguments: names)
    func goldenHasCase(name: String) throws {
        #expect(try loadGolden()[name] != nil)
    }

    @Test("шаги плана", arguments: names)
    func steps(name: String) throws {
        let g = try #require(try loadGolden()[name])
        let got = buildPlan(g.input)
        #expect(got.count == g.steps.count)
        for (a, e) in zip(got, g.steps) {
            #expect(a.id == e.id)
            #expect(a.name == e.name)
            #expect(a.type.rawValue == e.type)
            #expect(a.duration == e.duration)
            #expect(a.reps == e.reps)
            #expect(a.restSec == e.restSec, "отдых у «\(e.name)» в \(name)")
            #expect(a.phase.rawValue == e.phase)
            #expect(a.setIndex == e.setIndex)
            #expect(a.totalSets == e.totalSets)
            #expect(a.side?.rawValue == e.side)
            #expect(a.setNo == e.setNo)
            #expect(a.setsTotal == e.setsTotal)
            #expect(a.countUp == e.countUp)
            #expect(a.amrap == e.amrap)
            #expect(a.noPlannedReps == e.noPlannedReps)
            #expect(a.perSide == e.perSide)
            #expect(a.exerciseId == e.exerciseId)
        }
    }

    @Test("общий отдых «у всех 30 с»", arguments: names)
    func restOverride(name: String) throws {
        let g = try #require(try loadGolden()[name])
        let got = applyRestOverride(buildPlan(g.input), 30).map(\.restSec)
        #expect(got == g.override30)
    }

    @Test("шаги для часов", arguments: names)
    func watchSteps(name: String) throws {
        let g = try #require(try loadGolden()[name])
        let got = toWatchSteps(buildPlan(g.input))
        #expect(got.count == g.watch.count)
        for (a, e) in zip(got, g.watch) {
            #expect(a.name == e.name); #expect(a.phase == e.phase)
            #expect(a.round == e.round); #expect(a.totalRounds == e.totalRounds)
            #expect(a.isTime == e.isTime); #expect(a.seconds == e.seconds)
            #expect(a.reps == e.reps); #expect(a.restSec == e.restSec); #expect(a.openEnded == e.openEnded)
        }
    }

    @Test("формат «на максимум»", arguments: names)
    func watchMaxReps(name: String) throws {
        let g = try #require(try loadGolden()[name])
        let got = toWatchSteps(buildPlan(g.input), format: "MAX_REPS")
        #expect(got.map(\.reps) == g.watchMax.map(\.reps))
        #expect(got.map(\.openEnded) == g.watchMax.map(\.openEnded))
    }
}
