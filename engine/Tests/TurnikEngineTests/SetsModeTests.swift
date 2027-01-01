import Testing
import Foundation
@testable import TurnikEngine

// «Сумма» (владелец, 23 и 31.12.2026): общее число на упражнение, порции как угодно, добил одно — следующее,
// после каждой порции отдых без таймера, о простое не напоминать. Обычные «Подходы» — OwnerFormatsTests.

private let t0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let go = ev(1, .started, 0)

private func spec(_ id: String, type: String = "REPS") -> ExerciseSpec { ExerciseSpec(id: id, nameRu: id, exerciseType: type) }
private func plan(_ items: [PlanItem], cycles: Int = 1) -> [PlanStep] {
    buildPlan(PlanInput(main: items, cycles: cycles, cycleRestSec: 90, restBetweenExerciseSec: 60, format: "VOLUME"))
}
private let pull = PlanItem(id: "a", reps: 50, restSec: 60, sets: 1, exercise: spec("pull"))
private let push = PlanItem(id: "b", reps: 10, restSec: 60, sets: 3, exercise: spec("push"))
/// Вступление основной части.
private let intro = 10.0

private func run(_ p: [PlanStep], _ events: [Event], now: Double) -> WorkoutState { reduce(plan: p, events: events, now: at(now)) }

@Suite("Сумма: набор общего числа")
struct SetsVolumeTests {
    @Test("один шаг на упражнение: цель = повторы × подходы")
    func oneStep() {
        let p = plan([pull, push])
        #expect(p.map(\.exerciseId) == ["pull", "push"])
        #expect(p.map(\.targetReps) == [50, 30])
        #expect(p.allSatisfy { $0.isSum && $0.restSec == 0 && $0.totalSets == 1 })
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
        #expect(s.plan[1].isSum && s.plan[1].targetReps == 24)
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

    @Test("«Сумма» длится хоть два часа: о простое не напоминаем")
    func sets() {
        let p = plan([pull])
        let evs = [go, ev(2, .stepCompleted(reps: 20), 1000)]
        #expect(run(p, evs, now: 1000 + 7200).idleSuspected == false)
        #expect(run(p, evs + [ev(3, .phaseSkipped, 1100)], now: 1100 + 7200).idleSuspected == false)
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

@Suite("Сумма: правки не ломают объём (аудит 24.12.2026)")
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

    @Test("замена начатого: новому упражнению достаётся остаток объёма, даже если своих повторов у него нет")
    func replaceKeepsVolume() {
        let p = plan([pull, push])
        let s = run(p, [go, ev(2, .stepCompleted(reps: 30), 100), edit(3, .replace(exerciseId: "pull", phase: .main, with: spec("row")), 110)], now: 111)
        #expect(s.plan[0].exerciseId == "row" && s.plan[0].targetReps == 20)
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

@Suite("Сумма: порядок упражнений")
struct SetsOrderTests {
    private let row = PlanItem(id: "c", reps: 10, sets: 1, exercise: spec("row"))

    @Test("стрелки меняют порядок впереди, объём у каждого свой")
    func moveAhead() {
        let s = run(plan([pull, push, row]), [go, edit(2, .move(from: "row", to: "push", phase: .main), 20)], now: 21)
        #expect(s.plan.map(\.exerciseId) == ["pull", "row", "push"])
        #expect(s.plan.map(\.targetReps) == [50, 10, 30])
        #expect(s.stepIndex == 0)
    }

    @Test("начатое упражнение подвинули назад — сделанная порция остаётся при нём, остаток добирается позже")
    func moveStarted() {
        for resting in [false, true] {
            var evs = [go, ev(2, .stepCompleted(reps: 20), 100)]
            if !resting { evs.append(ev(3, .phaseSkipped, 110)) }
            evs.append(edit(4, .move(from: "pull", to: "push", phase: .main), 120))
            if resting { evs.append(ev(5, .phaseSkipped, 130)) }
            var s = run(plan([pull, push]), evs, now: 131)
            #expect(s.plan.map(\.exerciseId) == ["push", "pull"], "отдых: \(resting)")
            #expect(s.stepIndex == 0 && s.phase == .exercise && s.targetDone == 0, "отдых: \(resting)")
            evs += [ev(6, .stepCompleted(reps: 30), 200), ev(7, .phaseSkipped, 210)]
            s = run(plan([pull, push]), evs, now: 211)
            #expect(s.stepIndex == 1 && s.targetDone == 20, "отдых: \(resting)")
            evs.append(ev(8, .stepCompleted(reps: 30), 300))
            #expect(run(plan([pull, push]), evs, now: 301).phase == .done, "отдых: \(resting)")
        }
    }
}

@Suite("Сумма: что подставлено")
struct SumPrefillTests {
    @Test("сначала ноль, потом число прошлого подхода; у следующего упражнения снова ноль")
    func prefill() {
        let p = plan([pull, push])
        #expect(sumPrefill(run(p, [go], now: 20)) == 0)
        var evs = [go, ev(2, .stepCompleted(reps: 20), 100), ev(3, .phaseSkipped, 110)]
        #expect(sumPrefill(run(p, evs, now: 111)) == 20)
        evs += [ev(4, .stepCompleted(reps: 15), 200), ev(5, .phaseSkipped, 210)]
        #expect(sumPrefill(run(p, evs, now: 211)) == 15)
        evs += [ev(6, .stepCompleted(reps: 15), 300), ev(7, .phaseSkipped, 310)]
        let s = run(p, evs, now: 311)
        #expect(s.stepIndex == 1 && sumPrefill(s) == 0)
    }
}

@Suite("Подстановка чисел: остаток и «на максимум»")
struct PrefillRulesTests {
    @Test("осталось меньше прошлого подхода — предлагается остаток") func notMoreThanLeft() {
        let evs = [go, ev(2, .stepCompleted(reps: 30), 100), ev(3, .phaseSkipped, 110)]   // подтягиваний 50
        #expect(sumPrefill(run(plan([pull]), evs, now: 111)) == 20)
        #expect(sumLeft(run(plan([pull]), evs, now: 111)).map(\.left) == [20])
    }

    @Test("на максимум: первый круг с нуля, во втором число первого") func maxRounds() {
        var input = PlanInput(main: [pull, PlanItem(id: "b", reps: 10, restSec: 60, sets: 1, exercise: spec("push"))], cycles: 2, cycleRestSec: 60, restBetweenExerciseSec: 60, format: "CIRCUIT")
        input.toMax = true
        let p = buildPlan(input)
        #expect(maxPrefill(run(p, [go], now: 20)) == 0)
        let evs = [go, ev(2, .stepCompleted(reps: 12), 100), ev(3, .phaseSkipped, 110)]
        #expect(maxPrefill(run(p, evs, now: 111)) == 0, "другое упражнение — ноль")
        let two = evs + [ev(4, .stepCompleted(reps: 0), 200), ev(5, .phaseSkipped, 210)]
        let s = run(p, two, now: 211)
        #expect(s.stepIndex == 2 && maxPrefill(s) == 12)
        #expect(s.results.last?.reps == 0, "не вписал — ноль")
    }
}
