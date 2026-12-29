import Testing
import Foundation
@testable import TurnikEngine

// Правки оставшейся части тренировки по ходу занятия (перенос из PlayerClient.tsx: replaceExercise, swapWithNext,
// setSetsFor, addRound, setTotalRounds, removeExerciseById, setRestFor, changeGlobalRest, skip).

private let t0 = Date(timeIntervalSince1970: 3_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let start = [Event(id: UUID(), seq: 1, at: at(0), kind: .started)]

private func item(_ id: String, reps: Int = 10, rest: Int = 20, sets: Int = 1, per: Bool = false) -> PlanItem {
    // Парой «левая/правая» идут только упражнения на время.
    PlanItem(id: id, reps: reps, durationSec: per ? 30 : nil, restSec: rest, sets: sets, restFixed: true,
             exercise: ExerciseSpec(id: id, nameRu: id.uppercased(), exerciseType: per ? "TIME" : "REPS", defaultReps: reps,
                                    perSide: per))
}
/// Три упражнения, три круга, заминка.
private func plan3x3() -> [PlanStep] {
    buildPlan(PlanInput(main: [item("a"), item("b"), item("c")], cycles: 3, cycleRestSec: 90,
                        cooldownItems: [item("z", reps: 5, rest: 0)]))
}
private func run(_ p: [PlanStep], _ e: [Event], now: Double) -> WorkoutState { reduce(plan: p, events: e, now: at(now)) }
/// Вступление 15 с, затем стоим на упражнении a круга 1.
private let inA = 16.0

private func edited(_ p: [PlanStep], _ edit: PlanEdit, now: Double = inA) -> WorkoutState {
    run(p, start + [ev(2, .planEdited(edit), now)], now: now)
}
private func ids(_ s: WorkoutState) -> [String] { s.plan.map(\.exerciseId) }

@Suite("Правки плана по ходу занятия")
struct PlanEditTests {
    @Test("убрать упражнение: уходит из всех оставшихся кругов, стоим на следующем")
    func removeExercise() {
        let p = plan3x3()
        let s = edited(p, .removeExercise(exerciseId: "a", phase: .main))
        #expect(!ids(s).contains("a")); #expect(ids(s).filter { $0 == "b" }.count == 3)
        #expect(s.phase == .exercise); #expect(s.plan[s.stepIndex].exerciseId == "b")
    }

    @Test("убрать нельзя до пустого плана")
    func removeAllRejected() {
        let one = buildPlan(PlanInput(main: [item("a")], cycles: 1, cycleRestSec: 0))
        let s = edited(one, .removeExercise(exerciseId: "a", phase: .main))
        #expect(s.plan.count == 1)
    }

    @Test("убрать упражнение на отдыхе: сделанное не возвращается в очередь")
    func removeOnRestKeepsDone() {
        let p = plan3x3()
        // a сделано в 20 с, идёт отдых после него
        let e = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .planEdited(.removeExercise(exerciseId: "a", phase: .main)), 21)]
        let s = run(p, e, now: 21)
        #expect(s.results.count == 1); #expect(s.plan[0].exerciseId == "a")          // прошлое круга 1 осталось
        #expect(ids(s).filter { $0 == "a" }.count == 1)                              // в круги 2 и 3 не попадёт
        #expect(s.phase == .rest)
    }

    @Test("убрать разминку: стоим на заставке основной части")
    func removeWarmup() {
        let p = buildPlan(PlanInput(main: [item("a")], cycles: 1, cycleRestSec: 0, warmupItems: [item("w", reps: 5, rest: 0)]))
        let s = run(p, start + [ev(2, .planEdited(.removePhase(.warmup)), 1)], now: 1)
        #expect(s.plan.allSatisfy { $0.phase != .warmup }); #expect(s.phase == .intro); #expect(s.plan[s.stepIndex].phase == .main)
    }

    @Test("убрать заминку, стоя в ней: тренировка заканчивается, а не возвращается к основной части")
    func removeCooldownInside() {
        let p = buildPlan(PlanInput(main: [item("a", reps: 5, rest: 0)], cycles: 1, cycleRestSec: 0, cooldownItems: [item("c", reps: 5, rest: 0)]))
        let evs = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 5), 2), ev(4, .phaseSkipped, 3)]
        #expect(run(p, evs, now: 3).plan[run(p, evs, now: 3).stepIndex].phase == .cooldown)
        let s = run(p, evs + [ev(5, .planEdited(.removePhase(.cooldown)), 4)], now: 4)
        #expect(s.phase == .done); #expect(s.results.filter { $0.phase == .main }.count == 1)
    }

    @Test("поменять местами: порядок меняется в каждом оставшемся круге")
    func swapAB() {
        let s = edited(plan3x3(), .swap(a: "a", b: "b", phase: .main))
        let main = s.plan.filter { $0.phase == .main }.map(\.exerciseId)
        let want: [String] = ["b", "a", "c", "b", "a", "c", "b", "a", "c"]
        #expect(main == want)
        #expect(s.phase == .exercise); #expect(s.plan[s.stepIndex].exerciseId == "b")
    }

    @Test("перенести упражнение на место другого, отдых остаётся на позиции")
    func moveCtoA() {
        let p = plan3x3()
        let restsBefore = p.filter { $0.phase == .main && $0.setIndex == 1 }.map(\.restSec)
        let s = edited(p, .move(from: "c", to: "a", phase: .main))
        let r1 = s.plan.filter { $0.phase == .main && $0.setIndex == 1 }
        #expect(r1.map(\.exerciseId) == ["c", "a", "b"]); #expect(r1.map(\.restSec) == restsBefore)
    }

    @Test("отдых упражнению: только ему и помечен ручным; общий его не перебивает")
    func restPerExercise() {
        let s = edited(plan3x3(), .setRest(exerciseId: "b", phase: .main, seconds: 45))
        let b = s.plan.filter { $0.exerciseId == "b" }
        #expect(b.allSatisfy { $0.restSec == 45 && $0.restUser })
        #expect(s.plan.filter { $0.exerciseId == "a" }.allSatisfy { !$0.restUser })
        let g = run(s.plan, start + [ev(2, .planEdited(.setRest(exerciseId: "b", phase: .main, seconds: 45)), inA),
                                      ev(3, .planEdited(.globalRest(10)), inA + 1)], now: inA + 1)
        #expect(g.plan.allSatisfy { !$0.restUser })                                 // кто последний, тот и прав
    }

    @Test("отдых у «левой» не ставится: между сторонами его нет")
    func restSkipsLeftSide() {
        let p = buildPlan(PlanInput(main: [item("a", per: true), item("b")], cycles: 1, cycleRestSec: 0))
        let s = edited(p, .setRest(exerciseId: "a", phase: .main, seconds: 60))
        #expect(s.plan.first { $0.side == .left }?.restSec == 0); #expect(s.plan.first { $0.side == .right }?.restSec == 60)
    }

    @Test("повторы и время упражнения во всех оставшихся кругах")
    func repsAndDuration() {
        let s = edited(plan3x3(), .setReps(exerciseId: "c", phase: .main, reps: 25))
        #expect(s.plan.filter { $0.exerciseId == "c" }.allSatisfy { $0.reps == 25 })
        #expect(edited(plan3x3(), .setReps(exerciseId: "c", phase: .main, reps: 5000)).plan.filter { $0.exerciseId == "c" }.allSatisfy { $0.reps == 5000 })
    }

    @Test("добавить круг: копия последнего перед заминкой, отдых между кругами возвращается")
    func addRound() {
        let p = plan3x3()
        let s = edited(p, .addRound)
        let main = s.plan.filter { $0.phase == .main }
        #expect(main.count == 12); #expect(main.allSatisfy { $0.totalSets == 4 })
        #expect(main.filter { $0.setIndex == 4 }.map(\.exerciseId) == ["a", "b", "c"])
        #expect(s.plan.last?.phase == .cooldown)
        #expect(main.filter { $0.setIndex == 3 }.last!.restSec >= 90)
        #expect(main.last!.restSec == 60)                                           // дальше заминка
    }

    @Test("убавить круги: не ниже текущего; последний перетекает в заминку")
    func setRounds() {
        let s = edited(plan3x3(), .setRounds(1))
        let main = s.plan.filter { $0.phase == .main }
        #expect(main.count == 3); #expect(main.allSatisfy { $0.totalSets == 1 }); #expect(main.last!.restSec == 60)
        // на втором круге нельзя опуститься ниже второго
        let e = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .phaseSkipped, 21), ev(4, .stepCompleted(reps: 10), 22),
                         ev(5, .phaseSkipped, 23), ev(6, .stepCompleted(reps: 10), 24), ev(7, .phaseSkipped, 25),
                         ev(8, .planEdited(.setRounds(1)), 26)]
        let s2 = run(plan3x3(), e, now: 26)
        #expect(s2.plan.filter { $0.phase == .main }.allSatisfy { $0.totalSets == 2 })
    }

    @Test("подходы: прибавить дублирует последний, убавить срезает с конца, сделанное не трогаем")
    func sets() {
        let p = buildPlan(PlanInput(main: [item("a", rest: 20, sets: 3), item("b")], cycles: 1, cycleRestSec: 0))
        let more = edited(p, .setSets(exerciseId: "a", phase: .main, total: 5))
        #expect(more.plan.filter { $0.exerciseId == "a" }.count == 5)
        #expect(more.plan.filter { $0.exerciseId == "a" }.allSatisfy { $0.setsTotal == 5 })
        let less = edited(p, .setSets(exerciseId: "a", phase: .main, total: 1))
        #expect(less.plan.filter { $0.exerciseId == "a" }.count == 1)
        // 2 подхода сделано: ниже двух не опустить
        let e = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .phaseSkipped, 21), ev(4, .stepCompleted(reps: 10), 22),
                         ev(5, .planEdited(.setSets(exerciseId: "a", phase: .main, total: 1)), 22.5)]
        let done = run(p, e, now: 22.5)
        #expect(done.plan.filter { $0.exerciseId == "a" }.count >= 2)
    }

    @Test("подходы: у «левая/правая» пара остаётся парой")
    func setsKeepSidePairs() {
        let p = buildPlan(PlanInput(main: [item("a", sets: 2, per: true)], cycles: 1, cycleRestSec: 0))
        #expect(p.count == 4)
        let s = edited(p, .setSets(exerciseId: "a", phase: .main, total: 3))
        #expect(s.plan.count == 6)
        let sides: [PlanStep.Side?] = [.left, .right, .left, .right, .left, .right]
        #expect(s.plan.map(\.side) == sides)
        let nos: [Int] = s.plan.compactMap(\.setNo)
        #expect(nos == [1, 1, 2, 2, 3, 3])
    }

    @Test("заменить упражнение: во всех оставшихся кругах, чужое ручное не переносится")
    func replace() {
        let spec = ExerciseSpec(id: "x", nameRu: "Новое", exerciseType: "TIME", defaultDurationSec: 40)
        let s = edited(plan3x3(), .replace(exerciseId: "a", phase: .main, with: spec))
        #expect(!ids(s).contains("a")); #expect(ids(s).filter { $0 == "x" }.count == 3)
        let x = s.plan.first { $0.exerciseId == "x" }!
        #expect(x.type == .time); #expect(x.duration == 40); #expect(x.planSec == nil); #expect(x.targetReps == nil)
        #expect(s.phase == .exercise); #expect(s.plan[s.stepIndex].exerciseId == "x")
        #expect(s.phaseRemaining == 40)                                              // таймер нового упражнения с нуля
    }

    @Test("заменить на «на каждую сторону»: шаги левая/правая, не один шаг")
    func replaceWithSides() {
        let spec = ExerciseSpec(id: "x", nameRu: "Выпады", exerciseType: "TIME", defaultDurationSec: 12, perSide: true)
        let s = edited(plan3x3(), .replace(exerciseId: "a", phase: .main, with: spec))
        let sides: [PlanStep.Side?] = [.left, .right, .left, .right, .left, .right]
        #expect(s.plan.filter { $0.exerciseId == "x" }.map(\.side) == sides)
    }

    @Test("заменить на отдыхе: сделанное не меняется")
    func replaceOnRest() {
        let spec = ExerciseSpec(id: "x", nameRu: "Новое", exerciseType: "REPS", defaultReps: 8)
        let e = start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .planEdited(.replace(exerciseId: "a", phase: .main, with: spec)), 21)]
        let s = run(plan3x3(), e, now: 21)
        #expect(s.plan[0].exerciseId == "a"); #expect(s.results[0].name == "A")
        #expect(ids(s).filter { $0 == "x" }.count == 2)
    }

    @Test("добавить упражнение после текущего во все оставшиеся круги")
    func addExercise() {
        let spec = ExerciseSpec(id: "n", nameRu: "Новое", exerciseType: "REPS", defaultReps: 9)
        let s = edited(plan3x3(), .add(after: "a", phase: .main, exercise: spec))
        let main = s.plan.filter { $0.phase == .main }.map(\.exerciseId)
        let want: [String] = ["a", "n", "b", "c", "a", "n", "b", "c", "a", "n", "b", "c"]
        #expect(main == want)
        #expect(s.plan.filter { $0.exerciseId == "n" }.allSatisfy { $0.reps == 9 && $0.planSec == nil && $0.targetReps == nil })
    }

    @Test("добавить на отдыхе: упражнение идёт следующим и во всех кругах")
    func addOnRest() {
        let spec = ExerciseSpec(id: "n", nameRu: "Новое", exerciseType: "REPS", defaultReps: 9)
        let s = run(plan3x3(), start + [ev(2, .stepCompleted(reps: 10), 20), ev(3, .planEdited(.add(after: "a", phase: .main, exercise: spec)), 21)], now: 21)
        let want: [String] = ["a", "n", "b", "c", "a", "n", "b", "c", "a", "n", "b", "c"]
        #expect(s.plan.filter { $0.phase == .main }.map(\.exerciseId) == want)
        #expect(s.phase == .rest)
    }

    @Test("добавить одностороннее: нечётные повторы округляются до чётных")
    func addPerSideEvenReps() {
        let spec = ExerciseSpec(id: "n", nameRu: "Новое", exerciseType: "REPS", defaultReps: 9, perSide: true, sideMode: "EACH")
        let s = edited(plan3x3(), .add(after: "a", phase: .main, exercise: spec))
        #expect(s.plan.filter { $0.exerciseId == "n" }.allSatisfy { $0.reps == 10 })
    }

    @Test("пропустить: шаг без результата, счётчик пропусков, в итог не идёт")
    func skip() {
        let s = run(plan3x3(), start + [ev(2, .skipped(reps: 0), 20)], now: 20)
        #expect(s.skippedCount == 1); #expect(s.summary.main.isEmpty)
        #expect(s.phase == .rest)                                                  // дальше обычный отдых, как после сделанного
        let after = run(plan3x3(), start + [ev(2, .skipped(reps: 0), 20)], now: 41)
        #expect(after.stepIndex == 1); #expect(after.phase == .exercise)
    }

    @Test("пропустить недоделанное с повторами: засчитывается сделанное")
    func skipPartialCounts() {
        let s = run(plan3x3(), start + [ev(2, .skipped(reps: 4), 20)], now: 20)
        #expect(s.skippedCount == 0); #expect(s.summary.main.first?.reps == 4)
    }

    @Test("правки и пропуск не к месту (идёт пауза/до старта) не ломают состояние")
    func ignoredOutsideRun() {
        let s = run(plan3x3(), [ev(1, .planEdited(.addRound), 0)], now: 5)
        #expect(s.status == .idle); #expect(s.plan.isEmpty || s.plan.count == 0 || s.status == .idle)
    }

    @Test("повтор события правки идемпотентен")
    func idempotent() {
        let e = ev(2, .planEdited(.addRound), inA)
        let s = run(plan3x3(), start + [e, e], now: inA)
        #expect(s.plan.filter { $0.phase == .main }.count == 12)
    }

    @Test("журнал: правка и пропуск переживают запись на диск и чтение")
    func journalRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("j-\(UUID()).jsonl")
        let j = try Journal(url: url)
        let spec = ExerciseSpec(id: "x", nameRu: "Новое", exerciseType: "TIME", defaultDurationSec: 40)
        let a = ev(1, .planEdited(.replace(exerciseId: "a", phase: .main, with: spec)), 1)
        let b = ev(2, .skipped(reps: 3), 2)
        try j.append(a); try j.append(b)
        let back = try Journal(url: url)
        #expect(back.events.map(\.kind) == [a.kind, b.kind])
    }
}

@Suite("Вернуть как была")
struct PlanRestoreTests {
    @Test("после правок оставшаяся часть снова как в исходном плане")
    func restoreAfterEdits() {
        let p = plan3x3()
        let r = run(p, start + [ev(2, .planEdited(.removeExercise(exerciseId: "b", phase: .main)), inA),
                                ev(3, .planEdited(.setRounds(2)), inA + 1),
                                ev(4, .planEdited(.globalRest(5)), inA + 2),
                                ev(5, .planEdited(.restore), inA + 3)], now: inA + 3)
        #expect(r.plan.map(\.exerciseId) == p.map(\.exerciseId))
        #expect(r.plan.map(\.setIndex) == p.map(\.setIndex))
        #expect(r.plan.allSatisfy { !$0.restUser })
        #expect(r.phase == .exercise); #expect(r.plan[r.stepIndex].exerciseId == "a")
    }

    @Test("сделанное остаётся сделанным: после первого упражнения оно не возвращается")
    func restoreKeepsDone() {
        let p = plan3x3()
        let r = run(p, start + [ev(2, .stepCompleted(reps: 10), inA + 1),
                                ev(3, .planEdited(.removeExercise(exerciseId: "c", phase: .main)), inA + 2),
                                ev(4, .planEdited(.restore), inA + 3)], now: inA + 3)
        #expect(r.plan.map(\.exerciseId) == p.map(\.exerciseId))
        #expect(r.results.count == 1)
        #expect(r.plan.count == p.count)
    }

    @Test("отмена правок окна: «вернуть как была» и повтор прежних правок даёт план до открытия окна")
    func cancelWindowEdits() {
        let p = plan3x3()
        let before: [PlanEdit] = [.removeExercise(exerciseId: "c", phase: .main), .setReps(exerciseId: "b", phase: .main, reps: 7)]
        var e = start
        for (i, x) in before.enumerated() { e.append(ev(2 + i, .planEdited(x), inA)) }
        let opened = run(p, e, now: inA)
        // В окне: заменили, убрали, поменяли подходы.
        let spec = ExerciseSpec(id: "q", nameRu: "Q", exerciseType: "REPS", defaultReps: 5)
        let inWindow: [PlanEdit] = [.replace(exerciseId: "b", phase: .main, with: spec), .removeExercise(exerciseId: "a", phase: .main), .setSets(exerciseId: "q", phase: .main, total: 4)]
        for x in inWindow { e.append(ev(e.count + 1, .planEdited(x), inA + 1)) }
        // Отмена: восстановить и повторить правки, бывшие до окна.
        e.append(ev(e.count + 1, .planEdited(.restore), inA + 2))
        for x in before { e.append(ev(e.count + 1, .planEdited(x), inA + 2)) }
        let cancelled = run(p, e, now: inA + 2)
        #expect(cancelled.plan == opened.plan)
        #expect(cancelled.stepIndex == opened.stepIndex)
    }

    @Test("убрали текущее упражнение на паузе: оно не засчитывается и дальше идёт следующее")
    func removeCurrentWhilePaused() {
        let p = plan3x3()
        let e = start + [ev(2, .stepCompleted(reps: 10), inA + 5),            // a сделано
                         ev(3, .phaseSkipped, inA + 10),                          // отдых пропущен: стоим на b
                         ev(4, .paused, inA + 12),
                         ev(5, .planEdited(.removeExercise(exerciseId: "b", phase: .main)), inA + 14),
                         ev(6, .resumed, inA + 15)]
        let s = run(p, e, now: inA + 20)
        #expect(!s.results.contains { $0.name == "B" })
        #expect(!s.plan.contains { $0.exerciseId == "b" })
    }

    @Test("заменили текущее упражнение на паузе: засчитывается новое, а не старое")
    func replaceCurrentWhilePaused() {
        let p = plan3x3()
        let spec = ExerciseSpec(id: "q", nameRu: "Q", exerciseType: "REPS", defaultReps: 5)
        let e = start + [ev(2, .stepCompleted(reps: 10), inA + 5), ev(3, .phaseSkipped, inA + 10), ev(4, .paused, inA + 12),
                         ev(5, .planEdited(.replace(exerciseId: "b", phase: .main, with: spec)), inA + 14), ev(6, .resumed, inA + 15),
                         ev(7, .stepCompleted(reps: 5), inA + 30)]
        let s = run(p, e, now: inA + 31)
        #expect(s.results.map(\.name).contains("Q"))
        #expect(!s.results.map(\.name).contains("B"))
    }
}
