import Testing
import Foundation
@testable import TurnikEngine

// Правила автоматики перенесены из PlayerClient.tsx: вступление фазы 15/10/5 с, «на время» уходит само,
// повторы в основной части ждут отметки, после последнего упражнения основной части отдыха нет.

private let t0 = Date(timeIntervalSince1970: 2_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }

private func timeStep(_ id: String, sec: Int, rest: Int = 0, phase: PlanStep.Phase = .main, index: Int = 1) -> PlanStep {
    PlanStep(id: id, name: id, type: .time, duration: sec, restSec: rest, phase: phase, setIndex: index)
}
private func repsStep(_ id: String, reps: Int = 10, rest: Int = 0, phase: PlanStep.Phase = .main) -> PlanStep {
    PlanStep(id: id, name: id, type: .reps, reps: reps, restSec: rest, phase: phase)
}
private func run(_ plan: [PlanStep], _ events: [Event], now: Double, _ o: RunOptions = RunOptions()) -> WorkoutState {
    reduce(plan: plan, events: events, now: at(now), options: o)
}
private let start = [Event(id: UUID(), seq: 1, at: at(0), kind: .started)]

@Suite("Фазы шага и таймеры")
struct TimelineTests {
    @Test("второй круг: упражнение стоит с тем числом повторов, которое сделал в первом")
    func repsRememberedAcrossCycles() {
        var a = PlanStep(id: "a1", name: "Отжимания", type: .reps, reps: 10, restSec: 0, phase: .main, setIndex: 1)
        a.exerciseId = "push"
        var b = PlanStep(id: "a2", name: "Отжимания", type: .reps, reps: 10, restSec: 0, phase: .main, setIndex: 2)
        b.exerciseId = "push"
        b.totalSets = 2
        // вступление 15 с, на 20-й отметили 30 повторов → сразу второй шаг (заставки между упражнениями нет)
        let s = run([a, b], start + [ev(2, .stepCompleted(reps: 30), 20)], now: 21)
        #expect(s.stepIndex == 1)
        #expect(s.plan[1].reps == 30)
    }

    @Test("старт основной части: вступление 10 с, остаток убывает")
    func mainIntro() {
        let p = [timeStep("a", sec: 30)]
        let s0 = run(p, start, now: 0), s5 = run(p, start, now: 5)
        #expect(s0.phase == .intro); #expect(s0.phaseRemaining == 10)
        #expect(s5.phaseRemaining == 5)
    }

    @Test("вступление разминки 5 с, заминки 10 с")
    func prepIntros() {
        #expect(run([timeStep("w", sec: 20, phase: .warmup)], start, now: 0).phaseRemaining == 5)
        let p = [timeStep("m", sec: 20), timeStep("c", sec: 20, phase: .cooldown)]
        // основная: 10 + 20 = 30 с, дальше вступление заминки
        let s = run(p, start, now: 36)
        #expect(s.phase == .intro); #expect(s.stepIndex == 1); #expect(s.phaseRemaining == 4)
    }

    @Test("после вступления идёт упражнение «на время», уходит само")
    func timeExerciseAutoAdvances() {
        let p = [timeStep("a", sec: 10), timeStep("b", sec: 10)]
        let mid = run(p, start, now: 15)
        #expect(mid.phase == .exercise); #expect(mid.stepIndex == 0); #expect(mid.phaseRemaining == 5)
        let next = run(p, start, now: 22)
        #expect(next.phase == .exercise); #expect(next.stepIndex == 1); #expect(next.phaseRemaining == 8)
    }

    @Test("между упражнениями отдых restSec")
    func restBetween() {
        let p = [timeStep("a", sec: 10, rest: 5), timeStep("b", sec: 10)]
        let s = run(p, start, now: 22)   // 10 вступление + 10 упражнение = 20; отдых 20..25
        #expect(s.phase == .rest); #expect(s.stepIndex == 0); #expect(s.phaseRemaining == 3)
        #expect(run(p, start, now: 31).stepIndex == 1)
    }

    @Test("заморозка: проснулись через долгое время — состояние как будто тикало")
    func frozenAppCatchesUp() {
        let p = [timeStep("a", sec: 10, rest: 5), timeStep("b", sec: 10)]
        let s = run(p, start, now: 33)   // вступление 0–10, a 10–20, отдых 20–25, b 25–35
        #expect(s.stepIndex == 1); #expect(s.phase == .exercise); #expect(s.phaseRemaining == 2)
        #expect(run(p, start, now: 1000).phase == .done)
    }

    @Test("повторы в основной части ждут отметки, сколько бы ни прошло")
    func repsWaitInMain() {
        let p = [repsStep("a"), repsStep("b")]
        let s = run(p, start, now: 500)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0); #expect(s.phaseRemaining == nil)
    }

    @Test("отметка «сделал» переводит дальше")
    func repsManualComplete() {
        let p = [repsStep("a"), repsStep("b")]
        let s = run(p, start + [ev(2, .stepCompleted(reps: 10), 20)], now: 21)
        #expect(s.stepIndex == 1); #expect(s.phase == .exercise)
    }

    @Test("с включённым автоотдыхом повторы уходят сами по расчётному времени")
    func repsAutoRest() {
        // 10 повторов × 3 с = 30 с, нижняя граница 10 с
        let p = [repsStep("a", reps: 10), repsStep("b")]
        let s = run(p, start, now: 15 + 31, RunOptions(autoRest: true))
        #expect(s.stepIndex == 1)
    }

    @Test("повторы в разминке уходят сами, отметки не ждут")
    func warmupRepsAuto() {
        let p = [repsStep("w", reps: 5, phase: .warmup), timeStep("m", sec: 30)]
        // вступление 5 с, расчётные 5×3 + 5 на подход = 20 с, нижняя граница 10 → 20
        let s = run(p, start, now: 5 + 21)
        #expect(s.stepIndex == 1)
    }

    @Test("бег (countUp) ждёт нажатия")
    func runWaits() {
        var r = timeStep("run", sec: 60); r.countUp = true
        let s = run([r, timeStep("b", sec: 10)], start, now: 400)
        #expect(s.stepIndex == 0); #expect(s.phase == .exercise); #expect(s.phaseRemaining == nil)
    }

    @Test("после последнего упражнения основной части отдыха нет, шаг заминки — через вступление")
    func noRestAfterLastMain() {
        let p = [timeStep("m", sec: 10, rest: 30), timeStep("c", sec: 10, phase: .cooldown)]
        let s = run(p, start, now: 26)   // 15 + 10 = 25, потом вступление заминки (10 с)
        #expect(s.phase == .intro); #expect(s.stepIndex == 1)
    }

    @Test("общий отдых из настроек перекрывает отдых шага, но не отдых, выставленный человеком")
    func restOverride() {
        var a = timeStep("a", sec: 10, rest: 5); a.restUser = false
        var b = timeStep("b", sec: 10, rest: 5); b.restUser = true
        let p = [a, b, timeStep("c", sec: 10)]
        let o = RunOptions(restOverride: 30)
        let s1 = run(p, start, now: 26, o)   // после a: отдых 30, начался на 20-й
        #expect(s1.phase == .rest); #expect(s1.phaseRemaining == 24)
        let s2 = run(p, start, now: 10 + 10 + 30 + 10 + 1, o)  // после b — 5, а не 30
        #expect(s2.phase == .rest); #expect(s2.phaseRemaining == 4)
    }

    @Test("межкруговая пауза берёт cycleRestOverride")
    func cycleRest() {
        let a = timeStep("a", sec: 10, rest: 90, index: 1)
        let b = timeStep("a", sec: 10, rest: 0, index: 2)
        let s = run([a, b], start, now: 21, RunOptions(cycleRestOverride: 45))
        #expect(s.phase == .rest); #expect(s.phaseRemaining == 44)
    }

    @Test("пауза замораживает таймер фазы")
    func pauseFreezes() {
        let p = [timeStep("a", sec: 30)]
        let s = run(p, start + [ev(2, .paused, 3)], now: 500)
        #expect(s.phase == .intro); #expect(s.phaseRemaining == 7)
        let r = run(p, start + [ev(2, .paused, 3), ev(3, .resumed, 103)], now: 105)
        #expect(r.phaseRemaining == 5)
    }

    @Test("последний шаг пройден → фаза done, статус ждёт finished")
    func doneAfterLast() {
        let s = run([timeStep("a", sec: 10)], start, now: 100)
        #expect(s.phase == .done); #expect(s.status == .running)
    }

    @Test("терминальные события гасят фазу")
    func terminalClearsPhase() {
        let s = run([timeStep("a", sec: 30)], start + [ev(2, .discarded, 3)], now: 50)
        #expect(s.phase == .none); #expect(s.phaseRemaining == nil)
    }

    @Test("время на повторы: нижняя граница по сложности (выход силой не 10 секунд)")
    func repsSecondsFloorByDifficulty() {
        let tl = { (d: Int?, reps: Int) -> Int in
            var s = PlanStep(id: "x", name: "x", type: .reps, reps: reps); s.difficulty = d
            return Timeline(plan: [s], options: RunOptions()).planSeconds(s)
        }
        #expect(tl(5, 2) == 40)    // 2×3 = 6 → граница 40
        #expect(tl(4, 2) == 25)
        #expect(tl(3, 1) == 10)    // 3 + 5 подход = 8 → граница 10
        #expect(tl(nil, 1) == 10)
        #expect(tl(3, 20) == 65)   // выше границы — расчёт 20×3 + 5 на подход к снаряду
    }

    @Test("тяжёлые упражнения считаются по сложности, а не «повтор = 3 секунды»: 8 выходов силой — не меньше минуты")
    func heavyByDifficulty() {
        let tl = { (d: Int?, reps: Int, spr: Double?) -> Int in
            var s = PlanStep(id: "x", name: "x", type: .reps, reps: reps); s.difficulty = d; s.secPerRep = spr
            return Timeline(plan: [s], options: RunOptions()).planSeconds(s)
        }
        #expect(tl(5, 8, nil) == 65)      // 8 × 7,5 + 5
        #expect(tl(4, 10, nil) == 50)     // 10 × 4,5 + 5
        #expect(tl(3, 10, nil) == 35)     // 10 × 3 + 5
        #expect(tl(2, 10, nil) == 35)
        #expect(tl(5, 8, 3) == 40)        // свои секунды на повтор у упражнения главнее сложности: 24 + 5 = 29 → граница 40
    }

    @Test("подход к снаряду: несколько секунд добавляются к каждому подходу на повторы всегда")
    func leadInAlways() {
        let tl = { (reps: Int) -> Int in
            var s = PlanStep(id: "x", name: "x", type: .reps, reps: reps); s.difficulty = 3
            return Timeline(plan: [s], options: RunOptions()).planSeconds(s)
        }
        #expect(tl(10) - tl(9) == 3)
        #expect(tl(10) == 10 * 3 + Timeline.leadInSeconds)
        #expect(Timeline.leadInSeconds == 5)
    }

    @Test("время на подход, выставленное руками, главнее расчёта; секунды на повтор и коэффициент сложности")
    func manualAndFactor() {
        var a = PlanStep(id: "a", name: "a", type: .reps, reps: 10); a.planSec = 77
        #expect(Timeline(plan: [a], options: RunOptions()).planSeconds(a) == 77)
        var b = PlanStep(id: "b", name: "b", type: .reps, reps: 10); b.secPerRep = 4
        #expect(Timeline(plan: [b], options: RunOptions(difficultyFactor: 0.85)).planSeconds(b) == 39)   // 10×4×0.85 + 5
    }
}

@Suite("Пропуск ожидания")
struct SkipWaitTests {
    @Test("пропуск заставки сразу начинает упражнение")
    func skipIntro() {
        let p = [timeStep("a", sec: 30)]
        let s = run(p, start + [ev(2, .phaseSkipped, 3)], now: 3)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0)
        // дальше время идёт от момента пропуска: 30 с упражнения, а не от старта
        #expect(run(p, start + [ev(2, .phaseSkipped, 3)], now: 13).phaseRemaining == 20)
    }

    @Test("пропуск отдыха сразу переводит к следующему шагу")
    func skipRest() {
        let p = [repsStep("a", rest: 60), repsStep("b")]
        let evs = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 10), 5), ev(4, .phaseSkipped, 8)]
        let s = run(p, evs, now: 8)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 1)
        #expect(run(p, Array(evs.dropLast()), now: 8).phase == .rest)   // без пропуска отдых шёл бы
    }

    @Test("пропуск отдыха при накопительной цели возвращает к тому же шагу")
    func skipRestRepeating() {
        var a = repsStep("a", rest: 60); a.targetReps = 30
        let p = [a, repsStep("b")]
        let evs = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 10), 5), ev(4, .phaseSkipped, 8)]
        let s = run(p, evs, now: 8)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0)
    }

    @Test("в упражнении и на паузе пропуск ничего не меняет")
    func ignoredElsewhere() {
        let p = [repsStep("a", rest: 60), repsStep("b")]
        let inExercise = start + [ev(2, .phaseSkipped, 1), ev(3, .phaseSkipped, 2)]
        #expect(run(p, inExercise, now: 2).phase == .exercise)
        #expect(run(p, inExercise, now: 2).stepIndex == 0)
        let paused = start + [ev(2, .paused, 1), ev(3, .phaseSkipped, 2)]
        let s = run(p, paused, now: 2)
        #expect(s.status == .paused); #expect(s.phase == .intro)
    }

    @Test("повтор того же события не пропускает дважды")
    func idempotent() {
        let p = [repsStep("a", rest: 60), repsStep("b")]
        let skip = ev(2, .phaseSkipped, 1)
        let s = run(p, start + [skip, skip], now: 1)
        #expect(s.phase == .exercise); #expect(s.stepIndex == 0)
    }
}

@Suite("Подгонка времени")
struct AdjustTimeTests {
    @Test("+15 на отдыхе удлиняет отдых, −15 укорачивает")
    func rest() {
        let p = [repsStep("a", rest: 60), repsStep("b")]
        let base = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 10), 5)]
        #expect(run(p, base, now: 10).phaseRemaining == 55)
        #expect(run(p, base + [ev(4, .timeAdjusted(seconds: 15), 10)], now: 10).phaseRemaining == 70)
        #expect(run(p, base + [ev(4, .timeAdjusted(seconds: -15), 10)], now: 10).phaseRemaining == 40)
    }

    @Test("отдых нельзя сократить до отрицательного: остаётся хотя бы секунда")
    func restFloor() {
        let p = [repsStep("a", rest: 20), repsStep("b")]
        let evs = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 10), 5), ev(4, .timeAdjusted(seconds: -60), 8)]
        let s = run(p, evs, now: 8)
        #expect(s.phase == .rest); #expect(s.phaseRemaining == 1)
    }

    @Test("±10 с в упражнении на время меняет оставшееся время")
    func exercise() {
        let p = [timeStep("a", sec: 30)]
        let evs = start + [ev(2, .phaseSkipped, 0), ev(3, .timeAdjusted(seconds: 10), 5)]
        #expect(run(p, evs, now: 5).phaseRemaining == 35)
    }

    @Test("без автоперехода «±10 с» меняют отсчёт подхода на повторы")
    func manualAllowance() {
        let manual = [repsStep("m"), repsStep("n")]
        let base = start + [ev(2, .phaseSkipped, 0)]
        let a = run(manual, base, now: 5).phaseAllowance!
        let plus = base + [ev(3, .timeAdjusted(seconds: 10), 5)]
        #expect(run(manual, plus, now: 5).phaseAllowance == a + 10)
        #expect(run(manual, plus, now: 5).phaseRemaining == nil)   // сам дальше не уходит
        #expect(run(manual, base + [ev(3, .timeAdjusted(seconds: -10), 5)], now: 5).phaseAllowance == a - 10)
        // Время вышло — «+10» даёт десять секунд от нажатия.
        #expect(run(manual, base + [ev(3, .timeAdjusted(seconds: 10), Double(a + 20))], now: Double(a + 20)).phaseAllowance == a + 30)
        // Ниже уже прошедшего не уходит.
        #expect(run(manual, base + [ev(3, .timeAdjusted(seconds: -999), 5)], now: 5).phaseAllowance == 6)
        // Следующее упражнение считается заново.
        let next = plus + [ev(4, .stepCompleted(reps: 10), 8)]
        #expect(run(manual, next, now: 8).phaseAllowance == run(manual, base + [ev(3, .stepCompleted(reps: 10), 8)], now: 8).phaseAllowance)
    }

    @Test("на заставке, на паузе и в упражнении без таймера подгонка не действует")
    func ignored() {
        let p = [timeStep("a", sec: 30)]
        #expect(run(p, start + [ev(2, .timeAdjusted(seconds: 10), 3)], now: 3).phaseRemaining == 7)   // заставка 10 − 3
        let paused = start + [ev(2, .phaseSkipped, 0), ev(3, .paused, 5), ev(4, .timeAdjusted(seconds: 10), 6)]
        #expect(run(p, paused, now: 6).phaseRemaining == 25)
        let manual = [repsStep("m")]   // основная часть, повторы, автоперехода нет
        let s = run(manual, start + [ev(2, .phaseSkipped, 0), ev(3, .timeAdjusted(seconds: 10), 5)], now: 5)
        #expect(s.phaseRemaining == nil)
    }

    @Test("повтор события не удлиняет дважды")
    func idempotent() {
        let p = [repsStep("a", rest: 60), repsStep("b")]
        let adj = ev(4, .timeAdjusted(seconds: 15), 10)
        let evs = start + [ev(2, .phaseSkipped, 1), ev(3, .stepCompleted(reps: 10), 5), adj, adj]
        #expect(run(p, evs, now: 10).phaseRemaining == 70)
    }
}
