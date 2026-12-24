import Testing
import Foundation
@testable import TurnikEngine

// Настройки тренировки по ходу (владелец, 24.12.2026): «Авто-отдых», «Адаптивное время» и отдых между сторонами
// действуют с момента нажатия и не переписывают уже пройденное.

private let t0 = Date(timeIntervalSince1970: 5_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private func set(_ seq: Int, _ e: PlanEdit, _ s: Double) -> Event { ev(seq, .planEdited(e), s) }
private let go = ev(1, .started, 0)
/// Вступление основной части.
private let intro = 10.0

private func spec(_ id: String, type: String = "REPS", perSide: Bool = false) -> ExerciseSpec {
    ExerciseSpec(id: id, nameRu: id, exerciseType: type, perSide: perSide)
}
private let pull = PlanItem(id: "a", reps: 10, restSec: 60, sets: 2, exercise: spec("pull"))
private let plank = PlanItem(id: "p", durationSec: 30, restSec: 60, sets: 2, exercise: spec("plank", type: "TIME", perSide: true))
private func plan(_ items: [PlanItem]) -> [PlanStep] { buildPlan(PlanInput(main: items, cycles: 1, cycleRestSec: 90)) }
private func run(_ p: [PlanStep], _ events: [Event], now: Double, options: RunOptions = RunOptions()) -> WorkoutState {
    reduce(plan: p, events: events, now: at(now), options: options)
}

@Suite("Настройки по ходу тренировки")
struct SettingsEditsTests {
    @Test("авто-отдых включили на идущем упражнении: отсчёт с момента нажатия, а не мгновенный переход")
    func autoRestOn() {
        let p = plan([pull])
        let evs = [go, set(2, .setAutoRest(true), 500)]
        let s = run(p, evs, now: 501)
        #expect(s.phase == .exercise && s.results.isEmpty)
        let left = s.phaseRemaining
        #expect(left != nil && left! > 5)
        #expect(run(p, evs, now: 500 + left! + 1).phase == .rest)
    }

    @Test("авто-отдых выключили: упражнение снова ждёт нажатия")
    func autoRestOff() {
        let p = plan([pull])
        let s = run(p, [go, set(2, .setAutoRest(false), intro + 3)], now: intro + 3000, options: RunOptions(autoRest: true))
        #expect(s.phase == .exercise && s.phaseRemaining == nil && s.results.isEmpty)
    }

    @Test("включение не переписывает пройденное")
    func pastStays() {
        let p = plan([pull])
        let evs = [go, ev(2, .stepCompleted(reps: 10), 400), set(3, .setAutoRest(true), 420)]
        let s = run(p, evs, now: 421)
        #expect(s.phase == .rest && s.stepIndex == 0 && s.results.map(\.seconds) == [390])
    }

    @Test("настройка на паузе действует после продолжения")
    func onPause() {
        let p = plan([pull])
        let evs = [go, ev(2, .paused, 100), set(3, .setAutoRest(true), 200), ev(4, .resumed, 300)]
        let s = run(p, evs, now: 301)
        #expect(s.phase == .exercise && s.phaseRemaining != nil)
    }

    @Test("адаптивное время выключили: темп этого занятия не учится")
    func adaptiveOff() {
        let p = plan([pull])
        let on = RunOptions(adaptiveTime: true)
        #expect(!run(p, [go, ev(2, .stepCompleted(reps: 10), 100)], now: 101, options: on).learnedPace.isEmpty)
        let s = run(p, [go, set(2, .setAdaptive(false), 20), ev(3, .stepCompleted(reps: 10), 100)], now: 101, options: on)
        #expect(s.learnedPace.isEmpty)
    }

    @Test("отдых между сторонами: действует сразу, в том числе на следующий переход")
    func sideRest() {
        let p = plan([plank])
        // intro 10 → левая 30 с → отдых 15 с → правая
        let evs = [go, set(2, .setSideRest(15), 12)]
        let s = run(p, evs, now: intro + 31)
        #expect(s.phase == .rest && s.phaseRemaining == 14)
        #expect(run(p, evs, now: intro + 46).plan[s.stepIndex + 1].side == .right)
    }

    @Test("«вернуть как была» настройку не отменяет")
    func restoreKeeps() {
        let p = plan([plank])
        let s = run(p, [go, set(2, .setSideRest(15), 12), set(3, .restore, 14)], now: 14 + 31)   // упражнение после возврата идёт заново
        #expect(s.phase == .rest && s.phaseRemaining == 14)
    }

    @Test("правка переживает журнал и передачу")
    func codable() throws {
        for e in [PlanEdit.setAutoRest(true), .setAdaptive(false), .setSideRest(20)] {
            let back = try JSONDecoder().decode(PlanEdit.self, from: JSONEncoder().encode(e))
            #expect(back == e)
        }
    }
}

@Suite("Калории за повторы следуют за записями (аудит 24.12.2026)")
struct RepEnergyTests {
    private func r(_ id: String, _ reps: Int, _ end: Int) -> StepResult {
        StepResult(id: id, name: id, phase: .main, reps: reps, seconds: 0, round: 1, endedAt: end)
    }

    @Test("исправили или удалили запись — калории пересчитались; подход с пульсом второй раз не считается")
    func follows() {
        var e = RepEnergy()
        #expect(e.update([r("a", 100, 10)], byPulse: false) { _ in 0.5 } == 50)
        #expect(e.update([r("a", 10, 10)], byPulse: false) { _ in 0.5 } == 5)
        #expect(e.update([r("a", 10, 10), r("a", 20, 90)], byPulse: true) { _ in 0.5 } == 5)
        #expect(e.update([r("a", 20, 90)], byPulse: false) { _ in 0.5 } == 0)
    }
}
