import Testing
@testable import TurnikEngine

@Suite("Фразы событий (P-311, P-323, P-427)")
struct EventSoundTests {
    @Test("тренировка пройдена — «отличная работа», в том числе после последней отметки рукой")
    func done() { #expect(finishSound(finishedByPlan: true) == "great_work") }

    @Test("завершили досрочно — «стоп»")
    func early() { #expect(finishSound(finishedByPlan: false) == "stop") }

    @Test("упражнение на время кончилось само — длинный сигнал; рукой и повторы — без него")
    func timedEnd() {
        let time = PlanStep(id: "a", name: "a", type: .time)
        let reps = PlanStep(id: "b", name: "b", type: .reps)
        #expect(endSignal(finished: time, byHand: false) == "end")
        #expect(endSignal(finished: time, byHand: true) == nil)
        #expect(endSignal(finished: reps, byHand: false) == nil)
    }
}

@Suite("Сигнал старта упражнения (P-322)")
struct StartSignalTests {
    @Test("в основной части — «go», в разминке и заминке — мягкий тик")
    func start() {
        #expect(startSignal(.main) == "go")
        #expect(startSignal(.warmup) == "tick")
        #expect(startSignal(.cooldown) == "tick")
    }
}
