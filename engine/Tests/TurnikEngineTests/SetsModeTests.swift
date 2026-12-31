import Testing
import Foundation
@testable import TurnikEngine

// «По подходам» (владелец, 23.12.2026): общий объём на упражнение, порции как угодно, строго по порядку,
// после каждой порции экран отдыха без таймера. Автопауза — после 3 минут без нажатия.

private let t0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let go = ev(1, .started, 0)

private func spec(_ id: String, type: String = "REPS") -> ExerciseSpec { ExerciseSpec(id: id, nameRu: id, exerciseType: type) }
private func built(_ items: [PlanItem], cycles: Int = 1) -> [PlanStep] {
    buildPlan(PlanInput(main: items, cycles: cycles, cycleRestSec: 90, restBetweenExerciseSec: 60, format: "SETS_REPS"))
}
/// Объём порциями при любых числах: проверяются правила набора, а не порог, с которого он включается.
private func plan(_ items: [PlanItem], cycles: Int = 1) -> [PlanStep] {
    items.flatMap { it -> [PlanStep] in
        guard it.exercise.exerciseType == "REPS" else { return built([it], cycles: cycles) }
        var s = mapStep(it, cycle: 1, totalSets: 1, phase: .main, restSec: 0)
        s.bySets = true; s.volumeSets = max(1, it.sets ?? 1) * cycles
        s.targetReps = it.targetReps ?? s.reps * s.volumeSets
        return [s]
    }
}
private let pull = PlanItem(id: "a", reps: 50, restSec: 60, sets: 1, exercise: spec("pull"))
private let push = PlanItem(id: "b", reps: 10, restSec: 60, sets: 3, exercise: spec("push"))
/// Вступление основной части.
private let intro = 10.0

private func run(_ p: [PlanStep], _ events: [Event], now: Double) -> WorkoutState { reduce(plan: p, events: events, now: at(now)) }

@Suite("По подходам: обычный подход и большой объём (владелец, 31.12.2026)")
struct PlainSetsTests {
    private func one(_ reps: Int, sets: Int = 1, target: Int? = nil) -> PlanItem {
        PlanItem(id: "x", reps: reps, restSec: 60, sets: sets, targetReps: target, exercise: spec("x"))
    }

    @Test("5, 10, 30, 40 — подход со своим числом, порций нет")
    func small() {
        for r in [5, 10, 30, 40] {
            let p = built([one(r, target: r)])
            #expect(p.count == 1 && p[0].reps == r && p[0].targetReps == nil && p[0].bySets && !p[0].isVolume)
        }
    }

    @Test("300 и 1000 — объём порциями")
    func big() {
        #expect(built([one(300, target: 300)]).map(\.targetReps) == [300])
        #expect(built([one(10, target: 1000)]).map(\.targetReps) == [1000])
        #expect(built([one(10, target: 1000)])[0].isVolume)
    }

    @Test("3 × 10 — три подхода подряд, потом следующее упражнение")
    func sets() {
        let p = built([one(10, sets: 3, target: 30), push])
        #expect(p.map(\.exerciseId) == ["x", "x", "x", "push", "push", "push"])
        #expect(p.map(\.setNo) == [1, 2, 3, 1, 2, 3])
        #expect(Set(p.map(\.id)).count == 6)
    }

    @Test("вписанная сумма делится на подходы, остаток в последнем")
    func custom() {
        #expect(built([one(10, sets: 3, target: 35)]).map(\.reps) == [10, 10, 10, 5])
        #expect(built([one(10, target: 35)]).map(\.reps) == [35])
    }

    @Test("одно нажатие засчитывает подход; отдых по таймеру; меньше — тоже подход")
    func onePress() {
        let p = built([one(40), push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 40), 60)], now: 61)
        #expect(s.results.map(\.reps) == [40] && s.phase == .rest && s.phaseRemaining != nil && !s.repeatsStep)
        let less = run(p, [go, ev(2, .stepCompleted(reps: 25), 60), ev(3, .phaseSkipped, 70)], now: 71)
        #expect(less.results.map(\.reps) == [25] && less.stepIndex == 1 && less.phase == .exercise)
    }
}

@Suite("По подходам: объём")
struct SetsVolumeTests {
    @Test("один шаг на упражнение: цель = повторы × подходы × круги")
    func oneStep() {
        let p = plan([pull, push], cycles: 2)
        #expect(p.map(\.exerciseId) == ["pull", "push"])
        #expect(p.map(\.targetReps) == [100, 60])
        #expect(p.allSatisfy { $0.bySets && $0.restSec == 0 && $0.totalSets == 1 })
    }

    @Test("50 = 20 + 20 + 10, потом следующее упражнение")
    func portions() {
        let p = plan([pull, push])
        var evs = [go, ev(2, .stepCompleted(reps: 20), 100)]
        var s = run(p, evs, now: 101)
        #expect(s.stepIndex == 0 && s.phase == .rest && s.targetDone == 20)
        evs += [ev(3, .phaseSkipped, 400), ev(4, .stepCompleted(reps: 20), 450), ev(5, .phaseSkipped, 800), ev(6, .stepCompleted(reps: 10), 850)]
        s = run(p, evs, now: 851)
        #expect(s.stepIndex == 0 && s.phase == .rest)
        #expect(s.results.map(\.reps) == [20, 20, 10])
        evs.append(ev(7, .phaseSkipped, 900))
        s = run(p, evs, now: 901)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
    }

    @Test("объём одним числом: больше, меньше сделанного и после замены")
    func volumeByNumber() {
        let p = plan([pull, push])
        let twenty = [go, ev(2, .stepCompleted(reps: 20), 100)]
        #expect(run(p, twenty + [ev(3, .planEdited(.setVolume(exerciseId: "pull", phase: .main, total: 300)), 110)], now: 111).plan[0].targetReps == 300)
        // Уже сделано больше, чем поставили: дальше — следующее упражнение.
        let s = run(p, twenty + [ev(3, .planEdited(.setVolume(exerciseId: "pull", phase: .main, total: 15)), 110), ev(4, .phaseSkipped, 120)], now: 121)
        #expect(s.stepIndex == 1)
        // Замена при вписанном объёме: из 300 сделано 20 — новому остаётся 280.
        let r = run(p, twenty + [ev(3, .planEdited(.setVolume(exerciseId: "pull", phase: .main, total: 300)), 110),
                                 ev(4, .planEdited(.replace(exerciseId: "pull", phase: .main, with: ExerciseSpec(id: "x", nameRu: "x", exerciseType: "REPS", defaultReps: 7))), 112)], now: 113)
        #expect(r.plan.first { $0.exerciseId == "x" }?.targetReps == 280)
    }

    @Test("отдых не кончается сам, отсчёта нет")
    func openRest() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 20), 100)], now: 100 + 3600)
        #expect(s.phase == .rest && s.phaseRemaining == nil)
        #expect(s.phaseElapsed == 3600)
    }

    @Test("на упражнении нет расчётного времени, и по таймеру оно не уходит")
    func noAllowance() {
        let p = plan([pull, push])
        let s = reduce(plan: p, events: [go], now: at(intro + 3000), options: RunOptions(autoRest: true))
        #expect(s.phase == .exercise && s.phaseAllowance == nil && s.phaseRemaining == nil)
    }

    @Test("после последней порции последнего упражнения отдыха нет")
    func noRestAtEnd() {
        let p = plan([pull])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 50), 100)], now: 101)
        #expect(s.phase == .done)
    }

    @Test("после порции последнего упражнения, пока объём не набран, отдых есть")
    func restOnLast() {
        let p = plan([pull])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 20), 100)], now: 101)
        #expect(s.phase == .rest && s.stepIndex == 0)
    }

    @Test("«пропустить» уходит к следующему упражнению, сделанное засчитано")
    func skip() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .skipped(reps: 7), 100), ev(3, .phaseSkipped, 200)], now: 201)
        #expect(s.stepIndex == 1)
        #expect(s.results.map(\.reps) == [7])
    }

    @Test("темп по подходам с отдыхом не запоминается")
    func noPace() {
        let p = plan([pull])
        let s = reduce(plan: p, events: [go, ev(2, .stepCompleted(reps: 20), 100)], now: at(101), options: RunOptions(adaptiveTime: true))
        #expect(s.learnedPace.isEmpty)
    }

    @Test("число подходов в правке меняет объём")
    func editSets() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .planEdited(.setSets(exerciseId: "push", phase: .main, total: 5)), 20)], now: 21)
        #expect(s.plan.map(\.targetReps) == [50, 50])
    }

    @Test("замена упражнения оставляет режим и объём")
    func replace() {
        let p = plan([pull, push])
        var dips = spec("dips"); dips.defaultReps = 8
        let s = run(p, [go, ev(2, .planEdited(.replace(exerciseId: "push", phase: .main, with: dips)), 20)], now: 21)
        #expect(s.plan.map(\.exerciseId) == ["pull", "dips"])
        #expect(s.plan[1].bySets && s.plan[1].targetReps == 24)
    }
}

@Suite("Смена формата по ходу")
struct FormatSwitchTests {
    private func circuit() -> [PlanStep] {
        buildPlan(PlanInput(main: [PlanItem(id: "a", reps: 10, restSec: 30, sets: 1, exercise: spec("pull")),
                                   PlanItem(id: "b", reps: 15, restSec: 30, sets: 1, exercise: spec("push"))],
                            cycles: 3, cycleRestSec: 60, format: "CIRCUIT"))
    }

    @Test("круговая → подходы: числа прежние, сделанный подход в счёте")
    func toSets() {
        let p = circuit()
        let s = run(p, [go, ev(2, .stepCompleted(reps: 10), 40), ev(3, .paused, 45), ev(4, .planEdited(.setBySets(true)), 46), ev(5, .resumed, 47)], now: 48)
        #expect(s.plan.filter(\.bySets).map(\.exerciseId) == ["pull", "pull", "push", "push", "push"])
        #expect(s.plan[s.stepIndex].exerciseId == "pull")
        let cur = s.plan[s.stepIndex]
        #expect(cur.targetReps == nil && cur.reps == 10 && cur.setNo == 2 && cur.setsTotal == 3)
    }

    @Test("подходы → круговая: остаток разложен по кругам")
    func toCircuit() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 20), 40), ev(3, .paused, 45), ev(4, .planEdited(.setBySets(false)), 46), ev(5, .resumed, 47)], now: 48)
        let ahead = s.plan[s.stepIndex...]
        #expect(ahead.allSatisfy { !$0.bySets && $0.targetReps == nil })
        #expect(ahead.filter { $0.exerciseId == "pull" }.map(\.reps).reduce(0, +) == 30)
        #expect(ahead.filter { $0.exerciseId == "push" }.map(\.reps).reduce(0, +) == 30)
    }
}

@Suite("Автопауза: 3 минуты")
struct IdleThreeMinutesTests {
    private func step(_ reps: Int) -> PlanStep { PlanStep(id: "a", name: "a", type: .reps, reps: reps) }

    @Test("после 3 минут без нажатия; длинному подходу — полтора расчётных времени")
    func circuit() {
        #expect(run([step(5)], [go], now: intro + 179).idleSuspected == false)
        #expect(run([step(5)], [go], now: intro + 181).idleSuspected)
        // 100 повторов: расчёт 305 с, предел 457,5 с.
        #expect(run([step(100)], [go], now: intro + 457).idleSuspected == false)
        #expect(run([step(100)], [go], now: intro + 458).idleSuspected)
    }

    @Test("по подходам 3 минуты считаются от порции, в том числе на отдыхе")
    func sets() {
        let p = plan([pull])
        let evs = [go, ev(2, .stepCompleted(reps: 20), 1000)]
        #expect(run(p, evs, now: 1000 + 179).idleSuspected == false)
        #expect(run(p, evs, now: 1000 + 181).idleSuspected)
    }

    @Test("обычный отдых по таймеру не подозрителен")
    func timedRest() {
        var a = step(10); a.restSec = 600
        let s = run([a, step(10)], [go, ev(2, .stepCompleted(reps: 10), 40)], now: 40 + 300)
        #expect(s.phase == .rest && s.idleSuspected == false)
    }
}

@Suite("Калории без пульса")
struct RepsEnergyTests {
    private let body = BodyProfile(kg: 80, age: 30)
    private var step: PlanStep { PlanStep(id: "a", name: "Подтягивания", type: .reps, reps: 50) }

    @Test("стоять на упражнении на повторы — это отдых")
    func waitingIsRest() {
        let work = body.kcalPerSecond(heartRate: 0, step: step, resting: false, extraKg: 0)
        #expect(work == body.kcalPerSecond(heartRate: 0, step: step, resting: true, extraKg: 0))
    }

    @Test("повторы добавляют свою энергию; 20 минут и 50 минут ожидания не меняют её")
    func reps() {
        let fifty = body.kcalForReps(step: step, reps: 50, extraKg: 0)
        #expect(fifty > 0)
        #expect(abs(body.kcalForReps(step: step, reps: 25, extraKg: 0) * 2 - fifty) < 0.001)
    }

    @Test("незнакомое название и пустой профиль не дают ноль")
    func fallback() {
        let s = PlanStep(id: "a", name: "Нечто", type: .reps, reps: 10)
        #expect(BodyProfile().kcalForReps(step: s, reps: 10, extraKg: 0) > 0)
    }

    @Test("упражнение на время считается по MET, как раньше")
    func timed() {
        let plank = PlanStep(id: "p", name: "Планка", type: .time, duration: 60)
        #expect(body.kcalPerSecond(heartRate: 0, step: plank, resting: false, extraKg: 0)
                > body.kcalPerSecond(heartRate: 0, step: plank, resting: true, extraKg: 0))
    }
}

private func edit(_ seq: Int, _ e: PlanEdit, _ s: Double) -> Event { ev(seq, .planEdited(e), s) }
private func sided(_ id: String) -> PlanItem {
    PlanItem(id: id, durationSec: 30, restSec: 60, sets: 2, exercise: ExerciseSpec(id: id, nameRu: id, exerciseType: "TIME", perSide: true))
}

@Suite("По подходам: правки не ломают объём (аудит 24.12.2026)")
struct SetsEditsTests {
    @Test("объём стал меньше сделанного — сразу следующее упражнение, а не тупик «осталось 0»")
    func volumeBelowDone() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 30), 100), ev(3, .phaseSkipped, 110), edit(4, .setReps(exerciseId: "pull", phase: .main, reps: 20), 120)], now: 121)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
    }

    @Test("запись дописали до всего объёма — дальше следующее упражнение")
    func editedUpToGoal() {
        let p = plan([pull, push])
        let evs = [go, ev(2, .stepCompleted(reps: 30), 100), ev(3, .resultEdited(index: 0, reps: 50), 110)]
        #expect(run(p, evs, now: 111).phase == .rest)
        #expect(run(p, evs + [ev(4, .phaseSkipped, 120)], now: 121).stepIndex == 1)
        let onExercise = [go, ev(2, .stepCompleted(reps: 30), 100), ev(3, .phaseSkipped, 110), ev(4, .resultEdited(index: 0, reps: 50), 115)]
        let s = run(p, onExercise, now: 116)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
    }

    @Test("опечатку исправили на отдыхе — упражнение продолжается")
    func typoFixed() {
        let p = plan([pull, push])
        for fix in [EventKind.resultEdited(index: 0, reps: 10), .resultRemoved(index: 0)] {
            let s = run(p, [go, ev(2, .stepCompleted(reps: 50), 100), ev(3, fix, 110), ev(4, .phaseSkipped, 120)], now: 121)
            #expect(s.stepIndex == 0 && s.phase == .exercise)
        }
    }

    @Test("удалили запись, уже уйдя дальше, — возвращаемся добрать, потом продолжаем с того же места")
    func removedAfterLeaving() {
        let row = PlanItem(id: "c", reps: 10, sets: 1, exercise: spec("row"))
        let p = plan([pull, push, row])
        let gone: [Event] = [go, ev(2, .stepCompleted(reps: 50), 100), ev(3, .phaseSkipped, 110), ev(4, .stepCompleted(reps: 30), 150), ev(5, .phaseSkipped, 160)]
        #expect(run(p, gone, now: 161).stepIndex == 2)
        var evs = gone + [ev(6, .resultRemoved(index: 0), 170)]
        var s = run(p, evs, now: 171)
        #expect(s.stepIndex == 0 && s.phase == .rest && s.targetDone == 0)
        evs += [ev(7, .phaseSkipped, 180), ev(8, .stepCompleted(reps: 50), 230), ev(9, .phaseSkipped, 240)]
        s = run(p, evs, now: 241)
        #expect(s.stepIndex == 2 && s.phase == .exercise)   // закрытый «push» второй раз не предлагается
        #expect(s.results.map(\.reps) == [30, 50])
    }

    @Test("удалили запись, но объём всё равно набран, — остаёмся где были")
    func removedExtra() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 10), 50), ev(3, .phaseSkipped, 60), ev(4, .stepCompleted(reps: 60), 100), ev(5, .phaseSkipped, 110), ev(6, .resultRemoved(index: 0), 120)], now: 121)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
    }

    @Test("пропущенное упражнение после возврата снова не предлагается")
    func skippedStaysSkipped() {
        let row = PlanItem(id: "c", reps: 10, sets: 1, exercise: spec("row"))
        let p = plan([pull, push, row])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 50), 100), ev(3, .phaseSkipped, 110), ev(4, .skipped(reps: 0), 120), ev(5, .resultRemoved(index: 0), 130),
                        ev(6, .phaseSkipped, 140), ev(7, .stepCompleted(reps: 50), 200), ev(8, .phaseSkipped, 210)], now: 211)
        #expect(s.stepIndex == 2 && s.phase == .exercise)
    }

    @Test("начали в «подходах» → круги: кругов столько, сколько подходов, объём цел")
    func roundsFromSets() {
        func rounds(_ p: [PlanStep]) -> (Int, [String: Int]) {
            let s = run(p, [go, edit(2, .setBySets(false), 5)], now: 6)
            let m = s.plan.filter { $0.phase == .main }
            return (m.map(\.setIndex).max() ?? 0, Dictionary(grouping: m, by: \.exerciseId).mapValues { $0.reduce(0) { $0 + $1.reps } })
        }
        let a = PlanItem(id: "a", reps: 10, sets: 5, exercise: spec("pull")), b = PlanItem(id: "b", reps: 10, sets: 5, exercise: spec("push"))
        let a2 = PlanItem(id: "a2", reps: 10, sets: 5, exercise: spec("pull")), b2 = PlanItem(id: "b2", reps: 10, sets: 5, exercise: spec("push"))
        let twice = rounds(plan([a, b, a2, b2]))            // «Неоконченная тренировка»: блок повторяется
        #expect(twice.0 == 5 && twice.1 == ["pull": 100, "push": 100])
        let big = PlanItem(id: "x", reps: 10, sets: 1, targetReps: 300, exercise: spec("squat"))
        let one = rounds(plan([big]))
        #expect(one.0 == 10 && one.1 == ["squat": 300])
    }

    @Test("замена начатого: новому упражнению достаётся остаток объёма, даже если своих повторов у него нет")
    func replaceKeepsVolume() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 30), 100), edit(3, .replace(exerciseId: "pull", phase: .main, with: spec("row")), 110)], now: 111)
        #expect(s.plan[0].exerciseId == "row" && s.plan[0].targetReps == 20)
    }

    @Test("между сторонами в «подходах» нет отдыха с ожиданием нажатия")
    func sidesGoThrough() {
        let p = plan([sided("plank"), push])
        let s = run(p, [go], now: intro + 31)
        #expect(s.phase == .exercise && s.plan[s.stepIndex].side == .right)
    }

    @Test("круги → подходы → круги: кругов столько же, стороны остаются парой")
    func roundTrip() {
        let p = buildPlan(PlanInput(main: [pull, sided("plank")], cycles: 2, cycleRestSec: 90, restBetweenExerciseSec: 60, format: "STANDARD"))
        let s = run(p, [go, ev(2, .stepCompleted(reps: 50), 100), edit(3, .setBySets(true), 110), edit(4, .setBySets(false), 120)], now: 121)
        let main = s.plan.filter { $0.phase == .main }
        #expect(main.map(\.setIndex).max() == 2)
        for (i, x) in main.enumerated() where x.side == .left {
            #expect(i + 1 < main.count && main[i + 1].side == .right && main[i + 1].setIndex == x.setIndex)
            #expect(x.restSec == 0)
        }
        #expect(main.filter { $0.type == .reps }.reduce(0) { $0 + $1.reps } == 100)   // 50 повторов × 2 круга
    }
}
