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

@Suite("Лесенка по правилу «от, до, шаг, обратно»")
struct LadderRuleTests {
    @Test("ступени", arguments: [
        (Ladder(from: 1, to: 5), [1, 2, 3, 4, 5]),
        (Ladder(from: 2, to: 10, step: 4, back: true), [2, 6, 10, 6, 2]),
        (Ladder(from: 10, to: 50, step: 10, back: true), [10, 20, 30, 40, 50, 40, 30, 20, 10]),
        (Ladder(from: 20, to: 15), [20, 19, 18, 17, 16, 15]),
        (Ladder(from: 1, to: 6, step: 2), [1, 3, 5, 6]),
        (Ladder(from: 5, to: 5, back: true), [5]),
        (Ladder(from: 0, to: 3, step: 0), [1, 2, 3]),
    ])
    func rungs(_ l: Ladder, _ want: [Int]) { #expect(l.reps == want) }

    @Test("правило узнаётся по числам и строит те же числа")
    func recognise() {
        #expect(Ladder([10, 20, 30, 40, 50, 40, 30, 20, 10]) == Ladder(from: 10, to: 50, step: 10, back: true))
        #expect(Ladder([3, 2, 1]) == Ladder(from: 3, to: 1))
        #expect(Ladder([10, 20, 30, 40, 50, 40, 30, 30]) == nil)   // «Жим»: конец расставлен вручную
        #expect(Ladder([10]) == nil && Ladder([5, 5, 5]) == nil)
    }
}

/// Лесенка словами владельца (31.12.2026): память project_turnik-owner-answers, раздел «Лесенка».
@Suite("Лесенка — отдельный формат")
struct LadderFormatTests {
    private let t0 = Date(timeIntervalSince1970: 5_000_000)
    private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: t0.addingTimeInterval(s), kind: k) }
    private func run(_ p: [PlanStep], _ e: [Event], _ now: Double) -> WorkoutState { reduce(plan: p, events: e, now: t0.addingTimeInterval(now)) }
    private func rows(_ ex: String, _ n: [Int], time: Bool = false) -> [PlanItem] {
        n.enumerated().map { PlanItem(id: "\(ex)\($0)", reps: time ? nil : $1, durationSec: time ? $1 : nil, restSec: 60, sets: 1,
                                      exercise: ExerciseSpec(id: ex, nameRu: ex, exerciseType: time ? "TIME" : "REPS")) }
    }
    private func plan(_ items: [PlanItem]) -> [PlanStep] { buildPlan(PlanInput(main: items, cycles: 1, cycleRestSec: 0, format: "LADDER")) }
    private let to40 = [10, 40, 30]

    @Test("ступени по порядку, отдых одинаковый, «3 из 9» без слова «подход»")
    func order() {
        let p = plan(rows("dips", [10, 20, 30, 40, 50, 40, 30, 20, 10]))
        #expect(p.map(\.reps) == [10, 20, 30, 40, 50, 40, 30, 20, 10])
        #expect(p.allSatisfy { $0.restSec == 60 && $0.isLadder })
        #expect(setMark(p, at: 2) == RoundMark(kind: .rung, number: 3, total: 9))
    }

    @Test("два упражнения: сначала вся лесенка первого, потом вся второго, счёт ступеней у каждого свой")
    func two() {
        let p = plan(rows("pull", [1, 2, 3]) + rows("dips", [2, 4]))
        #expect(p.map(\.exerciseId) == ["pull", "pull", "pull", "dips", "dips"])
        #expect(setMark(p, at: 3) == RoundMark(kind: .rung, number: 1, total: 2))
    }

    @Test("сделал 32 из 40 — отдых, ещё 8, потом следующая ступень")
    func topUp() {
        let p = plan(rows("dips", to40))
        let e = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 10), 60), ev(3, .phaseSkipped, 61), ev(4, .stepCompleted(reps: 32), 120)]
        let rest = run(p, e, 130)
        #expect(rest.phase == .rest && rest.phaseRemaining == 50 && rest.repeatsStep && rest.stepIndex == 1)
        #expect(rest.plan[1].reps == 8)
        let more = run(p, e, 181)
        #expect(more.phase == .exercise && more.stepIndex == 1 && more.plan[1].reps == 8)
        let next = run(p, e + [ev(5, .stepCompleted(reps: 8), 200), ev(6, .phaseSkipped, 201)], 202)
        #expect(next.stepIndex == 2 && next.plan[2].reps == 30 && next.plan[1].reps == 40)
        #expect(next.results.map(\.reps) == [10, 32, 8])
    }

    @Test("вписал 32 кнопками, не дожидаясь «Сделал»: цель ступени прежняя")
    func typed() {
        let p = plan(rows("dips", [40, 30]))
        let s = run(p, [ev(1, .started, 0), ev(2, .plannedRepsSet(step: 0, reps: 32), 20), ev(3, .stepCompleted(reps: 32), 30)], 31)
        #expect(s.phase == .rest && s.repeatsStep && s.plan[0].reps == 8)
    }

    @Test("последнюю ступень добирают после обычного отдыха")
    func last() {
        let p = plan(rows("dips", [20]))
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 15), 30)], 31)
        #expect(s.phase == .rest && s.phaseRemaining == 59)
        let end = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 15), 30), ev(3, .phaseSkipped, 31), ev(4, .stepCompleted(reps: 5), 50)], 51)
        #expect(end.phase == .done)
    }

    @Test("сделал больше — дальше следующая ступень со своим числом")
    func more() {
        let s = run(plan(rows("dips", [10, 20])), [ev(1, .started, 0), ev(2, .stepCompleted(reps: 14), 30), ev(3, .phaseSkipped, 31)], 32)
        #expect(s.stepIndex == 1 && s.plan[1].reps == 20)
    }

    @Test("исправленное на одной ступени остаётся только на ней")
    func one() {
        let p = plan(rows("dips", [10, 20, 10]))
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 10), 30), ev(3, .plannedRepsSet(step: 1, reps: 25), 35)], 36)
        #expect(s.plan.map(\.reps) == [10, 25, 10])
        let done = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 10), 30), ev(3, .plannedRepsSet(step: 1, reps: 25), 35), ev(4, .phaseSkipped, 36),
                           ev(5, .stepCompleted(reps: 20), 60)], 61)
        #expect(done.repeatsStep && done.plan[1].reps == 5)
    }

    @Test("«пропустить» закрывает только эту ступень, правка записи её не возвращает")
    func skip() {
        let p = plan(rows("dips", to40))
        let e = [ev(1, .started, 0), ev(2, .skipped(reps: 4), 30)]
        #expect(run(p, e, 31).repeatsStep == false)
        #expect(run(p, e + [ev(3, .resultEdited(index: 0, reps: 5), 32)], 33).repeatsStep == false)
        #expect(run(p, e + [ev(3, .phaseSkipped, 32)], 33).stepIndex == 1)
    }

    @Test("исправил запись на отдыхе с 40 на 32 — остаток появляется")
    func editOnRest() {
        let s = run(plan(rows("dips", [40, 30])), [ev(1, .started, 0), ev(2, .stepCompleted(reps: 40), 30), ev(3, .resultEdited(index: 0, reps: 32), 32)], 33)
        #expect(s.phase == .rest && s.repeatsStep && s.plan[0].reps == 8)
    }

    @Test("вернулся к недобранной порции и подтвердил — счёт тот же")
    func back() {
        let p = plan(rows("dips", [40, 30]))
        let e = [ev(1, .started, 0), ev(2, .stepCompleted(reps: 32), 30), ev(3, .stepBack, 32), ev(4, .stepCompleted(reps: 0), 33)]
        let s = run(p, e, 34)
        #expect(s.repeatsStep && s.plan[0].reps == 8 && s.results.map(\.reps) == [32])
    }

    @Test("лесенка по секундам")
    func seconds() {
        let p = plan(rows("plank", [20, 40, 20], time: true))
        let s = run(p, [ev(1, .started, 0)], 31)
        #expect(p.map(\.duration) == [20, 40, 20] && s.phase == .rest && !s.repeatsStep)
    }

    @Test("замена упражнения оставляет ступени")
    func replace() {
        let p = plan(rows("dips", [10, 20, 30]))
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 10), 30),
                        ev(3, .planEdited(.replace(exerciseId: "dips", phase: .main, with: ExerciseSpec(id: "push", nameRu: "push", exerciseType: "REPS", defaultReps: 8))), 31)], 32)
        #expect(s.plan.map(\.reps) == [10, 20, 30] && s.plan.map(\.exerciseId) == ["dips", "push", "push"])
        #expect(Set(s.plan.map(\.id)).count == 3)
    }

    @Test("в тренировке остаются задуманные ступени, а не сделанные порции; голос — только число")
    func remembered() throws {
        let p = plan(rows("dips", [40, 30]))
        let s = run(p, [ev(1, .started, 0), ev(2, .stepCompleted(reps: 32), 30), ev(3, .plannedRepsSet(step: 1, reps: 35), 31), ev(4, .finished, 40)], 41)
        let v = try #require(doneVersion(base: p, state: s, format: "LADDER"))
        #expect(v.items.map(\.reps) == [40, 35] && v.items.allSatisfy { $0.targetReps == nil } && v.format == nil)
        var named = p[0]; named.voiceId = "x"
        #expect(Voice.files(for: named) == ["name/x.m4a", "num/40.m4a"])
    }
}
