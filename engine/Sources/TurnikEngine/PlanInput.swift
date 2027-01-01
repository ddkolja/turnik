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
    /// Идентификатор упражнения в старом приложении: по нему находится записанное голосом название.
    public var legacyId: String?

    public init(id: String, nameRu: String, nameEn: String? = nil, exerciseType: String? = nil, defaultReps: Int? = nil,
                defaultDurationSec: Int? = nil, perSide: Bool? = nil, sideMode: String? = nil, isWeighted: Bool? = nil, legacyId: String? = nil) {
        self.legacyId = legacyId
        self.id = id; self.nameRu = nameRu; self.nameEn = nameEn; self.exerciseType = exerciseType
        self.defaultReps = defaultReps; self.defaultDurationSec = defaultDurationSec
        self.perSide = perSide; self.sideMode = sideMode; self.isWeighted = isWeighted
    }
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
    /// Вес отягощения, заданный в плане тренировки, кг.
    public var weightKg: Double?
    /// Номер круга, если круги состоят из разных упражнений.
    public var roundNo: Int?
    /// «Сумма», начатая в другой день: сколько уже было сделано (в `targetReps` — остаток).
    public var doneBefore: Int?
    public var exercise: ExerciseSpec

    public init(id: String, reps: Int? = nil, durationSec: Int? = nil, restSec: Int? = nil, sets: Int? = nil,
                restFixed: Bool? = nil, amrap: Bool? = nil, targetReps: Int? = nil, weightKg: Double? = nil, exercise: ExerciseSpec) {
        self.weightKg = weightKg
        self.id = id; self.reps = reps; self.durationSec = durationSec; self.restSec = restSec; self.sets = sets
        self.restFixed = restFixed; self.amrap = amrap; self.targetReps = targetReps; self.exercise = exercise
    }
}

public struct PlanInput: Codable, Sendable, Equatable {
    /// Тренировка каталога (для отправки результата на сервер).
    public var workoutId: String?
    public var main: [PlanItem]
    public var cycles: Int
    public var cycleRestSec: Int
    /// Отдых между кругами играть ровно как задан (своя тренировка): без пола 120 с старого приложения, 0 — без отдыха.
    public var cycleRestExact: Bool?
    public var restBetweenExerciseSec: Int?
    /// Отдых между левой и правой стороной у упражнений на время (только основная часть); nil — без отдыха.
    public var sideRestSec: Int?
    public var warmupItems: [PlanItem] = []
    public var cooldownItems: [PlanItem] = []
    /// Формат тренировки с сервера: CIRCUIT, SETS_REPS, LADDER, FOR_TIME, AMRAP, EMOM, TABATA, MAX_REPS; VOLUME — «Сумма».
    public var format: String?
    /// «На максимум» поверх круговой или подходов: чисел нет, каждое упражнение — сколько сможешь. nil — как у формата.
    public var toMax: Bool?
    /// Идёт ли тренировка на максимум. MAX_REPS из каталога — это круговая на максимум.
    public var isMax: Bool {
        switch formatCode {
        case "", "CIRCUIT", "SETS_REPS", "FOR_TIME": return toMax ?? false
        case "MAX_REPS": return toMax ?? true
        default: return false
        }
    }
    /// Длина тренировки в минутах; у AMRAP — окно.
    public var durationMinutes: Int?
    /// Сложность тренировки 1…5: от неё зависит время на подход с повторами.
    public var difficulty: Int?
    /// Формат в верхнем регистре; пусто — обычная тренировка.
    public var formatCode: String { (format ?? "").uppercased() }
    /// Окно AMRAP, секунд (не меньше минуты; без длины — 20 минут, как в старом плеере).
    public var windowSec: Int { max(60, (durationMinutes ?? 20) * 60) }

    /// Правила таймеров плеера для формата: EMOM — подход с началом каждой минуты, табата — отдых 10 с.
    public var runOptions: RunOptions {
        var o: RunOptions
        switch (format ?? "").uppercased() {
        case "EMOM": o = RunOptions(format: .emom)
        case "TABATA": o = RunOptions(format: .tabata)
        default: o = RunOptions()
        }
        o.difficultyFactor = Self.difficultyFactor(difficulty)
        return o
    }

    /// Коэффициент времени на подход: чем тренировка сложнее, тем быстрее темп (как в старом плеере).
    public static func difficultyFactor(_ d: Int?) -> Double {
        switch Int(d ?? 3) { case ...1: return 1.15; case 2: return 1.07; case 3: return 1.0; case 4: return 0.92; default: return 0.85 }
    }

    public init(main: [PlanItem], cycles: Int, cycleRestSec: Int, restBetweenExerciseSec: Int? = nil,
                warmupItems: [PlanItem] = [], cooldownItems: [PlanItem] = [], format: String? = nil) {
        self.format = format
        self.main = main; self.cycles = cycles; self.cycleRestSec = cycleRestSec
        self.restBetweenExerciseSec = restBetweenExerciseSec
        self.warmupItems = warmupItems; self.cooldownItems = cooldownItems
    }
}
