#if DEBUG
import Foundation

/// Тренировка-образец для снимков экрана в симуляторе. В выпускной сборке её нет.
enum DemoData {
    static let workout = WorkoutDetail(
        id: "demo", name: "Железные плечи", rounds: 4, cycleRestSec: 120,
        steps: [
            Step(id: "w1", exerciseId: "", name: "Прыжки ноги вместе-врозь", phase: "WARMUP", round: 1, totalRounds: 1, isTime: true, seconds: 35, reps: 0, restSec: 0, perSide: false, openEnded: false),
            Step(id: "m1", exerciseId: "", name: "Отжимания на брусьях", phase: "MAIN", round: 3, totalRounds: 4, isTime: false, seconds: 0, reps: 20, restSec: 60, perSide: false, openEnded: false),
            Step(id: "m2", exerciseId: "", name: "Отжимания на кулаках", phase: "MAIN", round: 3, totalRounds: 4, isTime: false, seconds: 0, reps: 20, restSec: 60, perSide: false, openEnded: false),
        ],
        warmupCount: 1, cooldownCount: 0, defaultRest: 60, format: "CIRCUIT",
        windowSec: 1200, mainStart: 1, isRoutine: false, routineType: nil)

    /// `weight` — самый тесный случай: длинное название И ряд килограммов снизу.
    /// Ради него экран и правился: содержимое переставало влезать, и название
    /// уезжало вверх под плашку круга.
    static func live(resting: Bool, paused: Bool = false, weight: Bool = false) -> WatchSession.Live {
        var l = WatchSession.Live(
            workoutName: resting ? "ОТДЫХ" : "КРУГ 3/4",
            stepName: weight ? "Выпады с гантелями — Левая" : "Обратные отжимания от скамьи",
            nextName: "Отжимания на кулаках",
            resting: resting, paused: paused,
            stepIndex: 18, totalSteps: 49, reps: resting ? 0 : 20, seconds: 45,
            endsAt: Date().timeIntervalSince1970 * 1000 + 45_000,
            round: 3, totalRounds: 4,
            nextReps: resting ? 20 : -1, repsStep: !resting, elapsed: 754)
        if weight {
            l.weightKg = 7.5
            l.weightStep = true
        }
        return l
    }
}
#endif
