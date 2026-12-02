import Foundation

/// Описание упражнения из каталога — ровно те поля, что нужны сборке плана.
public struct ExerciseSpec: Codable, Sendable, Equatable {
    public var id: String
    public var nameRu: String
    public var nameEn: String?
    public var exerciseType: String?          // "REPS" | "TIME"
    public var defaultReps: Int?
    public var defaultDurationSec: Int?
    public var perSide: Bool?
    public var sideMode: String?              // "EACH" | …
    public var isWeighted: Bool?
}

/// Строка тренировки (упражнение в тренировке или элемент набора).
public struct PlanItem: Codable, Sendable, Equatable {
    public var id: String
    public var reps: Int?
    public var durationSec: Int?
    public var restSec: Int?
    public var sets: Int?
    public var restFixed: Bool?
    public var amrap: Bool?
    public var targetReps: Int?
    public var exercise: ExerciseSpec
}

public struct PlanInput: Codable, Sendable, Equatable {
    public var main: [PlanItem]
    public var cycles: Int
    public var cycleRestSec: Int
    public var restBetweenExerciseSec: Int?
    public var warmupItems: [PlanItem] = []
    public var cooldownItems: [PlanItem] = []

    public init(main: [PlanItem], cycles: Int, cycleRestSec: Int, restBetweenExerciseSec: Int? = nil,
                warmupItems: [PlanItem] = [], cooldownItems: [PlanItem] = []) {
        self.main = main; self.cycles = cycles; self.cycleRestSec = cycleRestSec
        self.restBetweenExerciseSec = restBetweenExerciseSec
        self.warmupItems = warmupItems; self.cooldownItems = cooldownItems
    }
}
