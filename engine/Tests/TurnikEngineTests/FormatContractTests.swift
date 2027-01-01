import Testing
import Foundation
@testable import TurnikEngine

// Договор по всем форматам сразу: одна и та же тренировка в каждом. Правка одного формата, задевшая другой, падает здесь.

private func item(_ id: String, _ reps: Int, sets: Int = 1, goal: Int? = nil) -> PlanItem {
    PlanItem(id: id, reps: reps, restSec: 30, sets: sets, targetReps: goal, exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: "REPS"))
}
/// «a40/30 b10/120» — упражнение, повторы и отдых после него, который на самом деле даст плеер.
private func played(_ format: String, _ items: [PlanItem], cycles: Int) -> String {
    var p = PlanInput(main: items, cycles: cycles, cycleRestSec: 120, format: format); p.cycleRestExact = true
    let plan = buildPlan(p), t0 = Date(timeIntervalSince1970: 6_000_000)
    var out: [String] = [], events = [Event(id: UUID(), seq: 1, at: t0, kind: .started)], now = 100.0
    for n in 0..<plan.count {
        events.append(Event(id: UUID(), seq: events.count + 1, at: t0.addingTimeInterval(now), kind: .stepCompleted(reps: plan[n].targetReps ?? plan[n].reps)))
        let s = reduce(plan: plan, events: events, now: t0.addingTimeInterval(now), options: p.runOptions)
        let rest = s.phase == .rest ? s.phaseRemaining.map { String(Int($0)) } ?? "∞" : "0"
        out.append("\(plan[n].name)\(plan[n].targetReps ?? plan[n].reps)/\(rest)")
        now += 1
        if s.phase == .rest { events.append(Event(id: UUID(), seq: events.count + 1, at: t0.addingTimeInterval(now), kind: .phaseSkipped)) }
        now += 100
    }
    return out.joined(separator: " ")
}

@Suite("Договор форматов")
struct FormatContractTests {
    private let two = [item("a", 40), item("b", 10)]

    @Test("круговая и всё, что идёт по кругу", arguments: ["CIRCUIT", "MAX_REPS", "FOR_TIME", "AMRAP", ""])
    func circuit(_ f: String) { #expect(played(f, two, cycles: 2) == "a40/30 b10/120 a40/30 b10/0") }

    @Test("подходы") func sets() { #expect(played("SETS_REPS", two, cycles: 2) == "a40/30 a40/30 b10/30 b10/0") }

    @Test("сумма") func sum() { #expect(played("VOLUME", [item("a", 10, goal: 1000), item("b", 10, goal: 500)], cycles: 1) == "a1000/∞ b500/0") }

    @Test("табата: отдых всегда 10 секунд") func tabata() { #expect(played("TABATA", two, cycles: 2) == "a40/10 b10/10 a40/10 b10/0") }

    @Test("каждую минуту: отдых — остаток минуты") func emom() {
        #expect(played("EMOM", two, cycles: 1).hasPrefix("a40/") && played("EMOM", two, cycles: 1).hasSuffix("b10/0"))
    }
}

@Suite("На максимум — признак поверх круговой и подходов")
struct ToMaxTests {
    private let t0 = Date(timeIntervalSince1970: 7_000_000)
    private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: t0.addingTimeInterval(s), kind: k) }
    private func input(_ f: String, max: Bool? = true) -> PlanInput {
        let plank = PlanItem(id: "p", durationSec: 60, restSec: 30, sets: 2, exercise: ExerciseSpec(id: "p", nameRu: "p", exerciseType: "TIME", legacyId: "p"))
        var pull = item("a", 40, sets: 2); pull.exercise.legacyId = "a"
        var p = PlanInput(main: [pull, plank], cycles: 1, cycleRestSec: 120, format: f)
        p.toMax = max
        return p
    }
    private func run(_ p: [PlanStep], _ e: [Event], _ now: Double, _ o: RunOptions = RunOptions()) -> WorkoutState { reduce(plan: p, events: e, now: t0.addingTimeInterval(now), options: o) }

    @Test("порядок, подходы и отдых те же, что без него", arguments: ["CIRCUIT", "SETS_REPS"])
    func sameShape(_ f: String) {
        let on = buildPlan(input(f)), off = buildPlan(input(f, max: false))
        #expect(on.map(\.id) == off.map(\.id) && on.map(\.restSec) == off.map(\.restSec) && on.map(\.reps) == off.map(\.reps))
        #expect(on.allSatisfy { $0.toMax } && !off.contains { $0.toMax })
    }

    @Test("голос говорит только название; впереди «макс»")
    func voice() {
        let p = buildPlan(input("SETS_REPS"))
        #expect(p.allSatisfy { Voice.files(for: $0).count == 1 })
        #expect(upcomingLabels(p, from: 0, limit: 4).allSatisfy { $0.count == "макс" })
    }

    @Test("само не уходит даже с авто-отдыхом; планка идёт вверх до нажатия")
    func waits() {
        let p = buildPlan(input("SETS_REPS"))
        var o = RunOptions(); o.autoRest = true
        let s = run(p, [ev(1, .started, 0)], 900, o)
        #expect(s.phase == .exercise && s.stepIndex == 0 && s.phaseAllowance == nil)
        let plank = p.firstIndex { $0.exerciseId == "p" }!
        var e = [ev(1, .started, 0)], t = 20.0
        for _ in 0..<plank { e += [ev(e.count + 1, .stepCompleted(reps: 5), t), ev(e.count + 2, .phaseSkipped, t + 1)]; t += 10 }
        #expect(run(p, e, t + 95, o).stepIndex == plank && run(p, e, t + 95, o).phase == .exercise)
        e.append(ev(e.count + 1, .stepCompleted(reps: 0), t + 95))
        #expect((104...105).contains(run(p, e, t + 96, o).results.last!.seconds))
    }

    @Test("не вписал — ноль, а не плановые 40; вписать можно потом")
    func honest() {
        let p = buildPlan(input("SETS_REPS"))
        var e = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 0), 30)]
        #expect(run(p, e, 31).results.last?.reps == 0)
        e.append(ev(3, .resultEdited(index: 0, reps: 27), 35))
        #expect(run(p, e, 36).results.last?.reps == 27)
    }

    @Test("замена упражнения остаётся на максимум; в версии — плановые числа")
    func edits() {
        let p = buildPlan(input("SETS_REPS"))
        let e = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 55), 30),
                 ev(3, .planEdited(.replace(exerciseId: "p", phase: .main, with: ExerciseSpec(id: "q", nameRu: "q", exerciseType: "REPS", defaultReps: 12))), 35)]
        let s = run(p, e, 36)
        #expect(s.plan.allSatisfy { $0.toMax })
        let v = doneVersion(base: p, state: s, format: "SETS_REPS")
        #expect(v?.toMax == true)
        #expect(v?.items.map(\.reps) == [40, 12])
        #expect(v?.items.map(\.sets) == [2, 2])
    }

    @Test("каталожная MAX_REPS — круговая на максимум, пока не выключили; табату признак не трогает")
    func formats() {
        #expect(input("MAX_REPS", max: nil).isMax && !input("MAX_REPS", max: false).isMax)
        #expect(!input("CIRCUIT", max: nil).isMax && !input("TABATA").isMax)
    }
}
