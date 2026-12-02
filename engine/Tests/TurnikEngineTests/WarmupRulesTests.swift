import Testing
import Foundation
@testable import TurnikEngine

// T-04 (Skin the Cat) и T-06 (стороны «15 + 15» во всех фазах).

private func spec(_ id: String, ru: String, en: String? = nil, type: String = "REPS",
                  perSide: Bool = false, reps: Int = 10) -> ExerciseSpec {
    ExerciseSpec(id: id, nameRu: ru, nameEn: en, exerciseType: type, defaultReps: reps,
                 defaultDurationSec: 30, perSide: perSide, sideMode: perSide ? "EACH" : nil, isWeighted: false)
}
private func item(_ e: ExerciseSpec, reps: Int? = nil) -> PlanItem {
    PlanItem(id: "i-" + e.id, reps: reps, durationSec: nil, restSec: nil, sets: nil, restFixed: nil, amrap: nil, exercise: e)
}
private let pushUps = spec("pu", ru: "Отжимания")
private let skin = spec("skin-the-cat", ru: "Скин-зе-кэт", en: "Skin the Cat", reps: 1)
private func plan(warm: [PlanItem] = [], cool: [PlanItem] = []) -> [PlanStep] {
    buildPlan(PlanInput(main: [item(pushUps)], cycles: 1, cycleRestSec: 90, warmupItems: warm, cooldownItems: cool))
}

@Suite("T-04: Skin the Cat в разминке")
struct SkinTheCatTests {
    @Test("шаг на 10 секунд по времени, без повторений")
    func tenSecondsTimed() {
        let s = plan(warm: [item(skin)])[0]
        #expect(s.phase == .warmup)
        #expect(s.type == .time)
        #expect(s.duration == 10)
    }
    @Test("узнаётся по английскому и по русскому названию")
    func recognizedByName() {
        let ruOnly = spec("x1", ru: "Скин-зе-кэт")
        let enOnly = spec("x2", ru: "Другое", en: "Skin The Cat")
        #expect(plan(warm: [item(ruOnly)])[0].duration == 10)
        #expect(plan(warm: [item(enOnly)])[0].duration == 10)
    }
    @Test("обычное упражнение разминки не затронуто")
    func otherUntouched() {
        let s = plan(warm: [item(pushUps, reps: 12)])[0]
        #expect(s.type == .reps)
        #expect(s.reps == 12)
    }
    @Test("уходит само через 10 секунд после вступления")
    func movesByItself() {
        let steps = plan(warm: [item(skin)])
        var t = Timeline(plan: steps, options: RunOptions())
        t.enterStep(0, at: 0)
        t.advance(to: 5)            // вступление разминки
        #expect(t.phase == .exercise)
        t.advance(to: 14.9)
        #expect(t.step == 0)
        t.advance(to: 15)
        #expect(t.step == 1)
    }
    @Test("в основной части Skin the Cat — обычное упражнение")
    func mainUntouched() {
        let s = buildPlan(PlanInput(main: [item(skin)], cycles: 1, cycleRestSec: 90))[0]
        #expect(s.phase == .main)
        #expect(s.duration != 10 || s.type == .reps)
    }
}

@Suite("T-06: стороны во всех фазах")
struct SidesEverywhereTests {
    private let curl = spec("lunge", ru: "Выпады", perSide: true, reps: 15)
    @Test("разминка: два шага — левая и правая")
    func warmupSplits() {
        let s = plan(warm: [item(curl)])
        #expect(s[0].side == .left && s[1].side == .right)
        #expect(s[0].phase == .warmup && s[1].phase == .warmup)
        #expect(s[0].reps == 15 && s[1].reps == 15)
    }
    @Test("заминка: два шага — левая и правая")
    func cooldownSplits() {
        let s = plan(cool: [item(curl)])
        let tail = s.suffix(2)
        #expect(tail.map(\.side) == [.left, .right])
        #expect(tail.allSatisfy { $0.phase == .cooldown })
    }
    @Test("основная часть по-прежнему делится")
    func mainSplits() {
        let s = buildPlan(PlanInput(main: [item(curl)], cycles: 1, cycleRestSec: 90))
        #expect(s.map(\.side) == [.left, .right])
    }
}
