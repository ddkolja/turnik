import Testing
import Foundation
@testable import TurnikEngine

// Отдых — любая цифра: между упражнениями, у всех сразу, между кругами (владелец, 11.12.2026).

private let t0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let start = [Event(id: UUID(), seq: 1, at: at(0), kind: .started)]
private func item(_ id: String) -> PlanItem {
    PlanItem(id: id, reps: 10, restSec: 20, sets: 1, restFixed: false,
             exercise: ExerciseSpec(id: id, nameRu: id.uppercased(), exerciseType: "REPS", defaultReps: 10))
}
private func twoRounds(cycleRest: Int, exact: Bool) -> [PlanStep] {
    var i = PlanInput(main: [item("a"), item("b")], cycles: 2, cycleRestSec: cycleRest)
    i.cycleRestExact = exact
    return buildPlan(i)
}
/// Полная длина идущего отдыха: прошедшее и оставшееся.
private func restTotal(_ s: WorkoutState) -> Int { Int(((s.phaseRemaining ?? 0) + s.phaseElapsed).rounded()) }
private func lastOfRoundOne(_ p: [PlanStep]) -> PlanStep { p.last { $0.phase == .main && $0.setIndex == 1 }! }

@Suite("Отдых: любая цифра")
struct RestFreedomTests {
    @Test("каталог: отдых между кругами не меньше 120 с, как в старом приложении")
    func catalogFloorKept() {
        #expect(lastOfRoundOne(twoRounds(cycleRest: 60, exact: false)).restSec == 120)
        #expect(lastOfRoundOne(twoRounds(cycleRest: 180, exact: false)).restSec == 180)
    }

    @Test("своя тренировка: отдых между кругами ровно такой, как задан, включая 0 и 5")
    func exactCycleRest() {
        #expect(lastOfRoundOne(twoRounds(cycleRest: 45, exact: true)).restSec == 45)
        #expect(lastOfRoundOne(twoRounds(cycleRest: 5, exact: true)).restSec == 5)
        #expect(lastOfRoundOne(twoRounds(cycleRest: 0, exact: true)).restSec == 0)
        #expect(lastOfRoundOne(twoRounds(cycleRest: 900, exact: true)).restSec == 900)
    }

    @Test("отдых после упражнения: любое число до часа, больше — час")
    func restAnyNumber() {
        let p = twoRounds(cycleRest: 60, exact: true)
        for (asked, got) in [(7, 7), (93, 93), (600, 600), (3600, 3600), (9999, 3600), (-5, 0)] {
            let s = reduce(plan: p, events: start + [ev(2, .planEdited(.setRest(exerciseId: "a", phase: .main, seconds: asked)), 16)], now: at(16))
            #expect(s.plan.filter { $0.exerciseId == "a" }.allSatisfy { $0.restSec == got }, "просили \(asked)")
        }
    }

    @Test("отдых у всех: любое число, ограничено часом")
    func globalAnyNumber() {
        let p = twoRounds(cycleRest: 60, exact: true)
        for (asked, got) in [(7, 7), (400, 400), (9999, 3600)] {
            let s = reduce(plan: p, events: start + [ev(2, .planEdited(.globalRest(asked)), 16), ev(3, .stepCompleted(reps: 10), 20)], now: at(21))
            #expect(s.phase == .rest); #expect(restTotal(s) == got, "просили \(asked)")
        }
    }

    @Test("отдых между кругами по ходу занятия: действует на границе круга")
    func cycleRestEdit() {
        let p = twoRounds(cycleRest: 120, exact: true)
        // a, b круга 1 сделаны; после b — отдых между кругами
        let base = start + [ev(2, .planEdited(.setCycleRest(75)), 16), ev(3, .stepCompleted(reps: 10), 20), ev(4, .phaseSkipped, 21), ev(5, .stepCompleted(reps: 10), 25)]
        let s = reduce(plan: p, events: base, now: at(26))
        #expect(s.phase == .rest); #expect(restTotal(s) == 75)
        let big = start + [ev(2, .planEdited(.setCycleRest(9999)), 16), ev(3, .stepCompleted(reps: 10), 20), ev(4, .phaseSkipped, 21), ev(5, .stepCompleted(reps: 10), 25)]
        #expect(restTotal(reduce(plan: p, events: big, now: at(26))) == 3600)
    }

    @Test("отдых между кругами меняется и пока он уже идёт")
    func cycleRestWhileResting() {
        let p = twoRounds(cycleRest: 120, exact: true)
        let ev1 = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .phaseSkipped, 21), ev(4, .stepCompleted(reps: 10), 25)]
        #expect(restTotal(reduce(plan: p, events: ev1, now: at(26))) == 120)
        let s = reduce(plan: p, events: ev1 + [ev(5, .planEdited(.setCycleRest(40)), 30)], now: at(31))
        #expect(s.phase == .rest); #expect(restTotal(s) == 40)
    }

    @Test("отдых после упражнения меняется и пока он идёт")
    func restWhileResting() {
        let p = twoRounds(cycleRest: 120, exact: true)
        let ev1 = start + [ev(2, .stepCompleted(reps: 10), 20)]
        #expect(restTotal(reduce(plan: p, events: ev1, now: at(21))) == 20)
        let s = reduce(plan: p, events: ev1 + [ev(3, .planEdited(.setRest(exerciseId: "a", phase: .main, seconds: 77)), 22)], now: at(23))
        #expect(s.phase == .rest); #expect(restTotal(s) == 77)
    }

    @Test("«+15» действует только на этот отдых: следующий снова как в тренировке")
    func adjustedRestOnce() {
        let ex = PlanItem(id: "a", reps: 10, restSec: 30, sets: 3, restFixed: false,
                          exercise: ExerciseSpec(id: "a", nameRu: "A", exerciseType: "REPS", defaultReps: 10))
        let p = buildPlan(PlanInput(main: [ex], cycles: 1, cycleRestSec: 120))
        // первый подход сделан в t=20 → отдых 30 с; +15 во время отдыха
        let first = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .timeAdjusted(seconds: 15), 21)]
        #expect(restTotal(reduce(plan: p, events: first, now: at(22))) == 45)
        // отдых кончился, второй подход сделан — следующий отдыха ещё после него
        let second = first + [ev(4, .stepCompleted(reps: 10), 80)]
        let s = reduce(plan: p, events: second, now: at(81))
        #expect(s.phase == .rest)
        #expect(restTotal(s) == 30)
    }

    @Test("сколько осталось до конца: уменьшается по ходу, у «Суммы» неизвестно")
    func timeLeft() {
        let ex = PlanItem(id: "a", durationSec: 40, restSec: 30, sets: 2, exercise: ExerciseSpec(id: "a", nameRu: "A", exerciseType: "TIME"))
        let p = buildPlan(PlanInput(main: [ex], cycles: 1, cycleRestSec: 120))
        #expect(reduce(plan: p, events: start, now: at(0)).secondsLeft == 10 + 40 + 30 + 40)   // заставка, подход, отдых, подход
        #expect(reduce(plan: p, events: start, now: at(20)).secondsLeft == 30 + 30 + 40)
        #expect(reduce(plan: p, events: start, now: at(60)).secondsLeft == 20 + 40)
        let sum = buildPlan(PlanInput(main: [PlanItem(id: "s", targetReps: 100, exercise: ExerciseSpec(id: "s", nameRu: "S", exerciseType: "REPS"))], cycles: 1, cycleRestSec: 0, format: "VOLUME"))
        #expect(reduce(plan: sum, events: start, now: at(20)).secondsLeft == nil)
    }

    @Test("«вернуть как была» снимает общий отдых и отдых между кругами")
    func restoreClearsOverrides() {
        let p = twoRounds(cycleRest: 120, exact: true)
        let edits = start + [ev(2, .planEdited(.setCycleRest(40)), 16), ev(3, .planEdited(.globalRest(33)), 17), ev(4, .planEdited(.restore), 18)]
        let s1 = reduce(plan: p, events: edits + [ev(5, .stepCompleted(reps: 10), 20)], now: at(21))
        #expect(restTotal(s1) == 20)                                                        // после a — как в плане
        let s2 = reduce(plan: p, events: edits + [ev(5, .stepCompleted(reps: 10), 20), ev(6, .phaseSkipped, 21), ev(7, .stepCompleted(reps: 10), 25)], now: at(26))
        #expect(restTotal(s2) == 120)                                                       // между кругами — как в плане
    }
}

@Suite("Отдых: что показать в окне правок")
struct RestShownTests {
    @Test("состояние отдаёт текущий общий отдых и отдых между кругами")
    func shown() {
        let p = twoRounds(cycleRest: 120, exact: true)
        #expect(reduce(plan: p, events: start, now: at(16)).restAll == nil)
        #expect(reduce(plan: p, events: start, now: at(16)).cycleRestNow == 120)
        let s = reduce(plan: p, events: start + [ev(2, .planEdited(.setCycleRest(55)), 16), ev(3, .planEdited(.globalRest(33)), 17)], now: at(18))
        #expect(s.restAll == 33); #expect(s.cycleRestNow == 55)
        let back = reduce(plan: p, events: start + [ev(2, .planEdited(.setCycleRest(55)), 16), ev(3, .planEdited(.restore), 17)], now: at(18))
        #expect(back.cycleRestNow == 120)
        let one = buildPlan(PlanInput(main: [item("a")], cycles: 1, cycleRestSec: 60))
        #expect(reduce(plan: one, events: start, now: at(16)).cycleRestNow == nil)       // кругов больше нет — отдыха между ними тоже
    }
}

@Suite("Отдых: журнал")
struct RestJournalTests {
    @Test("правка отдыха между кругами записывается в журнал и читается обратно")
    func cycleRestRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rest-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let j = try Journal(url: url)
        try j.append(Event(id: UUID(), seq: 1, at: at(0), kind: .planEdited(.setCycleRest(75))))
        try j.append(Event(id: UUID(), seq: 2, at: at(1), kind: .planEdited(.setCycleRest(nil))))
        let back = try Journal(url: url).events
        #expect(back.map(\.kind) == [.planEdited(.setCycleRest(75)), .planEdited(.setCycleRest(nil))])
    }
}

@Suite("Вес из плана")
struct PlanWeightTests {
    @Test("вес упражнения из плана доходит до шага; без веса — 0")
    func planWeight() {
        func it(_ id: String, _ w: Double?) -> PlanItem {
            PlanItem(id: id, reps: 8, restSec: 20, sets: 1, weightKg: w,
                     exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: "REPS", defaultReps: 8, isWeighted: true))
        }
        let p = buildPlan(PlanInput(main: [it("a", 12.5), it("b", nil), it("c", -3)], cycles: 1, cycleRestSec: 0))
        #expect(p.map(\.planWeightKg) == [12.5, 0, 0])
    }
}

@Suite("Сложность тренировки и время на подход")
struct DifficultyFactorTests {
    @Test("коэффициент: 1→1.15, 2→1.07, 3→1.0, 4→0.92, 5→0.85, нет→1.0")
    func table() {
        #expect([1, 2, 3, 4, 5].map { PlanInput.difficultyFactor($0) } == [1.15, 1.07, 1.0, 0.92, 0.85])
        #expect(PlanInput.difficultyFactor(nil) == 1.0)
        var i = PlanInput(main: [], cycles: 1, cycleRestSec: 0); i.difficulty = 5
        #expect(i.runOptions.difficultyFactor == 0.85)
    }
}

@Suite("«Дальше»: две стороны одной строкой")
struct UpcomingTests {
    @Test("сумма и по сторонам; обычные — просто число; время — секунды")
    func labels() {
        func item(_ id: String, per: Bool, type: String = "REPS", reps: Int = 15) -> PlanItem {
            PlanItem(id: id, reps: reps, durationSec: 30, restSec: 10, sets: 1,
                     exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: type, defaultReps: reps, perSide: per, sideMode: per ? "EACH" : nil))
        }
        let p = buildPlan(PlanInput(main: [item("a", per: false, reps: 8), item("b", per: true), item("c", per: true, type: "TIME"), item("d", per: false)], cycles: 1, cycleRestSec: 0))
        let u = upcomingLabels(p, from: 0)
        #expect(u.map(\.name) == ["a", "b", "c"]); #expect(u.map(\.count) == ["8", "30 · 15/15", "60 с · 30/30"])
        #expect(upcomingLabels(p, from: 0, limit: 4).last?.name == "d")
        // руками выставленные повторы стороны
        #expect(upcomingLabels(p, from: 1, overrides: [1: 10]).first?.count == "20 · 10/10")
    }
}
