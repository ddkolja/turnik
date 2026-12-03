import Testing
@testable import TurnikEngine

// Правила звуковых сигналов перенесены из PlayerClient.tsx (эффект отсчёта).
private func rep(_ id: String, phase: PlanStep.Phase = .main) -> PlanStep { PlanStep(id: id, name: id, type: .reps, phase: phase) }
private func timed(_ id: String) -> PlanStep { PlanStep(id: id, name: id, type: .time, duration: 30) }

@Suite("Звуковые сигналы")
struct CueTests {
    let plan = [rep("a"), rep("b"), timed("t")]

    @Test("перед самым первым стартом — слова от пяти до одного") func firstCountdown() {
        for n in 1...5 { #expect(cueName(phase: .intro, stepIndex: 0, plan: plan, remaining: n, entering: false) == "num\(n)") }
        #expect(cueName(phase: .intro, stepIndex: 0, plan: plan, remaining: 6, entering: false) == nil)
    }
    @Test("заставка основной части не первого шага — тик в последние 3 с") func laterIntro() {
        let p = [rep("w", phase: .warmup), rep("m")]
        #expect(cueName(phase: .intro, stepIndex: 1, plan: p, remaining: 3, entering: false) == "tick")
        #expect(cueName(phase: .intro, stepIndex: 1, plan: p, remaining: 4, entering: false) == nil)
    }
    @Test("вход в разминку и заминку — фраза, только на входе") func stageStart() {
        let p = [rep("w", phase: .warmup), rep("m"), rep("c", phase: .cooldown)]
        #expect(cueName(phase: .intro, stepIndex: 0, plan: p, remaining: 5, entering: true) == "warmup_start")
        #expect(cueName(phase: .intro, stepIndex: 2, plan: p, remaining: 10, entering: true) == "cooldown_start")
        #expect(cueName(phase: .intro, stepIndex: 2, plan: p, remaining: 9, entering: false) == nil)
    }
    @Test("отдых — тик в последние 3 с") func rest() {
        #expect(cueName(phase: .rest, stepIndex: 0, plan: plan, remaining: 1, entering: false) == "tick")
        #expect(cueName(phase: .rest, stepIndex: 0, plan: plan, remaining: 4, entering: false) == nil)
    }
    @Test("повторы с заложенным временем — сигнал за 10 с и в последние 5") func repsExercise() {
        for n in [10, 5, 4, 3, 2, 1] { #expect(cueName(phase: .exercise, stepIndex: 1, plan: plan, remaining: n, entering: false) == "tick") }
        #expect(cueName(phase: .exercise, stepIndex: 1, plan: plan, remaining: 7, entering: false) == nil)
    }
    @Test("упражнение на время — без сигналов") func timedExercise() {
        #expect(cueName(phase: .exercise, stepIndex: 2, plan: plan, remaining: 3, entering: false) == nil)
    }
    @Test("неверный индекс шага не падает") func badIndex() {
        #expect(cueName(phase: .rest, stepIndex: 9, plan: plan, remaining: 1, entering: false) == nil)
    }
}
