import Testing
@testable import TurnikEngine

@Suite("Уведомление о шаге (P-326)")
struct StepNoteTests {
    private var plan: [PlanStep] {
        var a = PlanStep(id: "a", name: "Отжимания", type: .reps, reps: 30, restSec: 60)
        a.side = .left
        return [a, PlanStep(id: "b", name: "Планка", type: .time, duration: 45)]
    }

    @Test("упражнение: название, сторона и число")
    func exercise() {
        #expect(stepNote(phase: .exercise, stepIndex: 0, plan: plan) == .exercise(name: "Отжимания", side: .left, reps: 30, seconds: nil))
        #expect(stepNote(phase: .exercise, stepIndex: 1, plan: plan) == .exercise(name: "Планка", side: nil, reps: nil, seconds: 45))
    }

    @Test("отдых: сколько секунд; заставка и конец — без уведомления")
    func rest() {
        #expect(stepNote(phase: .rest, stepIndex: 0, plan: plan) == .rest(seconds: 60))
        #expect(stepNote(phase: .intro, stepIndex: 0, plan: plan) == nil)
        #expect(stepNote(phase: .done, stepIndex: 2, plan: plan) == nil)
    }
}
