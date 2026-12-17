import Testing
import Foundation
@testable import TurnikEngine

// Форматы из PlayerClient.tsx: EMOM, Табата, адаптивное время, накопительная цель.

private let t0 = Date(timeIntervalSince1970: 3_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private func tstep(_ id: String, sec: Int, rest: Int = 30, set: Int = 1, ex: String = "") -> PlanStep {
    var s = PlanStep(id: id, name: id, type: .time, duration: sec, restSec: rest, phase: .main, setIndex: set); s.exerciseId = ex; return s
}
private func rstep(_ id: String, reps: Int, rest: Int = 30, set: Int = 1, ex: String = "", target: Int? = nil, diff: Int? = nil) -> PlanStep {
    var s = PlanStep(id: id, name: id, type: .reps, reps: reps, restSec: rest, phase: .main, setIndex: set)
    s.exerciseId = ex; s.targetReps = target; s.difficulty = diff; return s
}
private func run(_ plan: [PlanStep], _ events: [Event], now: Double, _ o: RunOptions) -> WorkoutState {
    reduce(plan: plan, events: events, now: at(now), options: o)
}
private let go = ev(1, .started, 0)

@Suite("Табата")
struct TabataTests {
    @Test("отдых всегда 10 секунд, после последнего — нет")
    func rest10() {
        let plan = [tstep("a", sec: 20, rest: 30), tstep("b", sec: 20, rest: 30), tstep("c", sec: 20, rest: 30)]
        let o = RunOptions(format: .tabata)
        let s = run(plan, [go], now: 10 + 20 + 1, o)        // вступление 10 + работа 20
        #expect(s.phase == .rest && s.stepIndex == 0)
        #expect(s.phaseRemaining == 9)
        let l = run(plan, [go], now: 10 + 20 + 10 + 20 + 10 + 20 + 1, o)
        #expect(l.phase == .done)
    }
    @Test("обычный формат: отдых из плана")
    func standardKeeps() {
        let plan = [tstep("a", sec: 20, rest: 30), tstep("b", sec: 20)]
        let s = run(plan, [go], now: 36, RunOptions())
        #expect(s.phaseRemaining == 24)
    }
}

@Suite("EMOM")
struct EmomTests {
    @Test("отдыхаем остаток минуты")
    func restToMinute() {
        let plan = [tstep("a", sec: 40, rest: 5), tstep("b", sec: 40)]
        let s = run(plan, [go], now: 10 + 40 + 1, RunOptions(format: .emom))
        #expect(s.phase == .rest)
        #expect(s.phaseRemaining == 19)                      // 60 − 40 = 20, прошла 1 с
    }
    @Test("работа дольше минуты: остаток от следующей минуты")
    func overMinute() {
        let plan = [tstep("a", sec: 70, rest: 5), tstep("b", sec: 40)]
        let s = run(plan, [go], now: 10 + 70 + 1, RunOptions(format: .emom))
        #expect(s.phaseRemaining == 49)                      // 60 − (70 % 60) = 50
    }
    @Test("ручная отметка: считается фактическое время")
    func manualSpent() {
        let plan = [rstep("a", reps: 10), rstep("b", reps: 10)]
        let s = run(plan, [go, ev(2, .stepCompleted(reps: 10), 10 + 25)], now: 10 + 25, RunOptions(format: .emom))
        #expect(s.phase == .rest)
        #expect(s.phaseRemaining == 35)
    }
    @Test("после последнего упражнения отдыха нет")
    func lastNoRest() {
        let plan = [tstep("a", sec: 40, rest: 0)]
        let s = run(plan, [go], now: 15 + 41, RunOptions(format: .emom))
        #expect(s.phase == .done)
    }
}

@Suite("Адаптивное время")
struct AdaptiveTests {
    private let plan = [rstep("a1", reps: 10, rest: 0, set: 1, ex: "e"), rstep("a2", reps: 10, rest: 0, set: 2, ex: "e")]
    private let o = RunOptions(adaptiveTime: true)
    private let o2 = RunOptions(autoRest: true, adaptiveTime: true)
    @Test("следующий круг: фактический темп на повтор")
    func learns() {
        // сделал за 20 с: (20 − 5 на подход) / 10 = 1,5 с на повтор; на втором круге 10×1,5 + 5 = 20 с
        let evs = [go, ev(2, .stepCompleted(reps: 10), 10 + 20)]
        let s = run(plan, evs, now: 10 + 20 + 1 + 0, o2)
        #expect(s.stepIndex == 1 && s.phase == .exercise)
        #expect(s.phaseRemaining == 19)
    }
    @Test("без включённого режима — расчётное время")
    func off() {
        let evs = [go, ev(2, .stepCompleted(reps: 10), 10 + 20)]
        let s = run(plan, evs, now: 10 + 20 + 1, RunOptions(autoRest: true))
        #expect(s.phaseRemaining == 34)                      // расчёт 10×3 + 5 на подход = 35 с, прошла 1 с
    }
    @Test("нереальный замер игнорируется")
    func impossible() {
        let p = [rstep("a1", reps: 20, rest: 0, ex: "e"), rstep("a2", reps: 20, rest: 0, set: 2, ex: "e")]
        // 20 повторов за 5 с: 5+2 = 7 < 14 → не верим
        let s = run(p, [go, ev(2, .stepCompleted(reps: 20), 15 + 5)], now: 15 + 5 + 1, o2)
        #expect(s.phaseRemaining == 64)                      // расчёт 20×3 + 5 = 65 с
    }
    @Test("потолок 2,5× расчётного")
    func cap() {
        var first = plan[0]; first.countUp = true            // ждёт нажатия, поэтому можно «долго»
        let p = [first, plan[1]]
        let evs = [go, ev(2, .stepCompleted(reps: 10), 15 + 200)]
        let s = run(p, evs, now: 15 + 200 + 1, o2)
        #expect(s.phaseRemaining == 79)                      // темп обрезан до 2,5×3 = 7,5 с на повтор: 75 + 5 = 80, прошла 1 с
    }
    @Test("граница берётся у шага, к которому применяем подстроенное время")
    func floorOfTargetStep() {
        let p = [rstep("a1", reps: 1, rest: 0, ex: "e", diff: 3), rstep("a2", reps: 1, rest: 0, set: 2, ex: "e", diff: 5)]
        let s = run(p, [go, ev(2, .stepCompleted(reps: 1), 15 + 1)], now: 15 + 1, o2)
        #expect(s.phaseRemaining == 40)
    }
    @Test("нижняя граница по сложности действует и здесь")
    func floorApplies() {
        let p = [rstep("a1", reps: 1, rest: 0, ex: "e", diff: 5), rstep("a2", reps: 1, rest: 0, set: 2, ex: "e", diff: 5)]
        let s = run(p, [go, ev(2, .stepCompleted(reps: 1), 15 + 1)], now: 15 + 1, o2)
        #expect(s.phaseRemaining == 40)
    }
}

@Suite("Накопительная цель")
struct TargetRepsTests {
    private let plan = [rstep("a", reps: 10, rest: 20, target: 30), rstep("b", reps: 10, rest: 0)]
    @Test("цель не набрана: после отдыха снова то же упражнение, без вступления")
    func repeatsSame() {
        let s = run(plan, [go, ev(2, .stepCompleted(reps: 12), 20)], now: 21, RunOptions())
        #expect(s.stepIndex == 0 && s.phase == .rest)
        let s2 = run(plan, [go, ev(2, .stepCompleted(reps: 12), 20)], now: 20 + 20, RunOptions())
        #expect(s2.stepIndex == 0 && s2.phase == .exercise)
        #expect(s2.targetDone == 12)
    }
    @Test("цель набрана суммой подходов — идём дальше")
    func reaches() {
        let evs = [go, ev(2, .stepCompleted(reps: 12), 20), ev(3, .stepCompleted(reps: 10), 45), ev(4, .stepCompleted(reps: 8), 70)]
        let s = run(plan, evs, now: 71, RunOptions())
        #expect(s.stepIndex == 0 && s.phase == .rest)
        let s2 = run(plan, evs, now: 91, RunOptions())
        #expect(s2.stepIndex == 1)
    }
    @Test("без отдыха повтор начинается сразу")
    func noRest() {
        let p = [rstep("a", reps: 10, rest: 0, target: 30), rstep("b", reps: 10)]
        let s = run(p, [go, ev(2, .stepCompleted(reps: 5), 20)], now: 21, RunOptions())
        #expect(s.stepIndex == 0 && s.phase == .exercise)
    }
    @Test("пропуск (0 повторов) цель не набирает, но шаг повторяется")
    func zeroRepeats() {
        let p = [rstep("a", reps: 10, rest: 0, target: 30), rstep("b", reps: 10)]
        let s = run(p, [go, ev(2, .stepCompleted(reps: 0), 20)], now: 21, RunOptions())
        #expect(s.stepIndex == 0)
    }
}

/// Формат приходит с сервера в плане и выбирает правила таймеров.
@Suite struct PlanFormatOptionsTests {
    private func input(_ fmt: String?) throws -> PlanInput {
        let f = fmt.map { "\"format\":\"\($0)\"," } ?? ""
        let json = "{\(f)\"main\":[],\"cycles\":1,\"cycleRestSec\":0,\"warmupItems\":[],\"cooldownItems\":[]}"
        return try JSONDecoder().decode(PlanInput.self, from: Data(json.utf8))
    }
    @Test func formatChoosesRunOptions() throws {
        #expect(try input("EMOM").runOptions.format == .emom)
        #expect(try input("tabata").runOptions.format == .tabata)
        #expect(try input("CIRCUIT").runOptions.format == .standard)
        #expect(try input(nil).runOptions.format == .standard)
    }
}
