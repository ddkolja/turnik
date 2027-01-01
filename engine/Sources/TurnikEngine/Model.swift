import Foundation

/// Шаг плана. План неизменяемый: версия плана — часть журнала.
public struct PlanStep: Sendable, Equatable {
    public enum StepType: String, Sendable, Equatable { case time = "TIME", reps = "REPS" }
    public enum Phase: String, Sendable, Equatable, Codable { case warmup = "WARMUP", main = "MAIN", cooldown = "COOLDOWN" }
    public enum Side: String, Sendable, Equatable { case left = "L", right = "R" }

    public var id: String
    public var name: String
    public var type: StepType
    public var duration: Int = 30
    public var reps: Int = 10
    public var restSec: Int = 0
    public var phase: Phase = .main
    public var setIndex: Int = 1
    public var totalSets: Int = 1
    public var side: Side?
    public var setNo: Int?
    public var setsTotal: Int?
    public var countUp = false
    public var amrap = false
    public var noPlannedReps = false
    /// Вся тренировка «на максимум». Плановые число и время остаются в шаге: по ним тренировка вернётся к обычной.
    public var toMax = false
    /// Подход «сколько сможешь»: число вписывают после него, само упражнение не уходит.
    public var openReps: Bool { phase == .main && type == .reps && (toMax || amrap) }
    /// Упражнение со снарядом: вес показываем и правим только у таких.
    public var weighted = false
    /// Вес из плана тренировки, кг (0 — не задан).
    public var planWeightKg = 0.0
    public var perSide = false
    public var exerciseId = ""
    /// Старый идентификатор упражнения — ключ записанного голосом названия (пусто, если озвучки нет).
    public var voiceId = ""
    /// Отдых выставлен человеком именно этому упражнению — общий отдых его не перебивает.
    public var restUser = false
    public var difficulty: Int?
    public var secPerRep: Double?
    /// Время на подход, выставленное руками.
    public var planSec: Int?
    /// Накопительная цель: подходы повторяются, пока сумма повторов не достигнет цели.
    public var targetReps: Int?
    /// Формат «Подходы»: все подходы упражнения подряд, отдых обычный.
    public var bySets = false
    /// Лесенка: у ступени своё число. Сделал меньше — после отдыха добираешь остаток, потом следующая ступень.
    public var isLadder = false
    /// «Сумма»: общее число набирается порциями, отдых без таймера.
    public var isSum = false
    /// Круги тренировки состоят из своих упражнений (у строк плана есть номер круга).
    public var ownRounds = false
    /// Из скольких подходов складывается объём (цель = повторы × это число).
    public var volumeSets = 1
    /// Отдых между сторонами этой тренировки, секунд: нужен, когда по ходу занятия шаги собираются заново.
    public var sideRest: Int?
    /// Сколько сторон делается за один шаг: 2 — повторы «на каждую сторону» одним упражнением.
    public var sides: Int { perSide && side == nil && type == .reps ? 2 : 1 }
    /// Повторов за шаг всего: `reps` — на одну сторону.
    public var totalReps: Int { reps * sides }
    /// «Какой круг (подход) из скольких» — только для основной части и только когда их больше одного.
    public var roundMark: RoundMark? {
        guard phase == .main else { return nil }
        if totalSets > 1 { return RoundMark(kind: .round, number: setIndex, total: totalSets) }
        if let n = setNo, let t = setsTotal, t > 1 { return RoundMark(kind: .set, number: n, total: t) }
        return nil
    }

    public init(id: String, name: String, type: StepType, duration: Int = 30, reps: Int = 10, restSec: Int = 0,
                phase: Phase = .main, setIndex: Int = 1, totalSets: Int = 1) {
        self.id = id; self.name = name; self.type = type; self.duration = duration; self.reps = reps
        self.restSec = restSec; self.phase = phase; self.setIndex = setIndex; self.totalSets = totalSets
    }
}

extension PlanStep {
    /// По чему запоминается вес: упражнение, а без него — название.
    public var weightKey: String { exerciseId.isEmpty ? name : exerciseId }
}

public struct RoundMark: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case round, set, rung }
    public let kind: Kind, number: Int, total: Int
    public init(kind: Kind, number: Int, total: Int) { self.kind = kind; self.number = number; self.total = total }
}

public enum EventKind: Sendable, Equatable {
    case started, paused, resumed
    case stepCompleted(reps: Int)
    /// Человек пропустил ожидание: заставку этапа или отдых. В упражнении и на паузе не действует.
    case phaseSkipped
    /// Подгонка времени текущего отдыха или упражнения с таймером: «+15 с», «−10 с». Остаток не меньше секунды.
    case timeAdjusted(seconds: Int)
    /// «Назад»: снять последний записанный результат и вернуться в то упражнение.
    case stepBack
    /// Вернулись к записанному подходу и решили сделать его заново: запись снимается, подход идёт с начала.
    case restarted
    /// Правка повторов уже записанного подхода (номер — в списке результатов).
    case resultEdited(index: Int, reps: Int)
    /// Удаление записанного подхода.
    case resultRemoved(index: Int)
    /// Стороны сделаны по-разному: у записанного подхода «на каждую сторону» слева и справа разное число.
    case sideRepsSet(index: Int, left: Int, right: Int)
    /// Повторы упражнения впереди (шаг плана с номером `step`), выставленные руками, например на отдыхе.
    case plannedRepsSet(step: Int, reps: Int)
    /// Правка оставшейся части тренировки (замена, порядок, подходы, круги, отдых). Действует только на то, что впереди.
    case planEdited(PlanEdit)
    /// «Пропустить упражнение»: шаг не делался, в итог не идёт (недоделанное с повторами засчитывается).
    case skipped(reps: Int)
    case finished, discarded, summaryDismissed
    /// «Продолжить» законченную раньше срока: тренировка снова на паузе, время с конца до продолжения — пауза.
    case reopened
}

/// Правки плана по ходу занятия. Каждая действует на упражнение во ВСЕХ оставшихся кругах — иначе порядок в кругах разъедется.
public enum PlanEdit: Sendable, Equatable, Codable {
    case removeExercise(exerciseId: String, phase: PlanStep.Phase)
    case removePhase(PlanStep.Phase)
    /// Другой набор разминки или заминки. Идущая часть начинается заново.
    case setRoutine(phase: PlanStep.Phase, items: [PlanItem])
    case setRest(exerciseId: String, phase: PlanStep.Phase, seconds: Int)
    case setReps(exerciseId: String, phase: PlanStep.Phase, reps: Int)
    case setDuration(exerciseId: String, phase: PlanStep.Phase, seconds: Int)
    /// Сколько подходов должно быть ВСЕГО в круге, считая уже сделанные.
    case setSets(exerciseId: String, phase: PlanStep.Phase, total: Int)
    /// «По подходам»: общий объём одним числом (1…10000), считая уже сделанное.
    case setVolume(exerciseId: String, phase: PlanStep.Phase, total: Int)
    case swap(a: String, b: String, phase: PlanStep.Phase)
    case move(from: String, to: String, phase: PlanStep.Phase)
    case addRound
    case setRounds(Int)
    case replace(exerciseId: String, phase: PlanStep.Phase, with: ExerciseSpec)
    /// Другой вариант на те же мышцы: меняется только движение, время, повторы, отдых и отсчёт остаются.
    case variant(exerciseId: String, phase: PlanStep.Phase, with: ExerciseSpec)
    /// Добавить упражнение после данного во все оставшиеся круги.
    case add(after: String, phase: PlanStep.Phase, exercise: ExerciseSpec)
    /// Общий «отдых у всех»; nil — снять. Выставленное руками на отдельных упражнениях сбрасывается.
    case globalRest(Int?)
    /// Отдых между кругами, секунд (0…3600); nil — как в плане. Действует и на идущий сейчас отдых между кругами.
    case setCycleRest(Int?)
    /// «Вернуть как была»: оставшаяся часть — снова по исходному плану; сделанное остаётся сделанным.
    case restore
    /// Сменить формат оставшейся основной части: «По подходам» (true) или по кругам (false).
    case setBySets(Bool)
    /// Настройки тренировки, переключённые по ходу: действуют с этого момента, пройденное не пересчитывается.
    case setAutoRest(Bool)
    case setAdaptive(Bool)
    /// Отдых между сторонами у упражнений на время, секунд.
    case setSideRest(Int)
    /// Вес снаряда, кг: действует на следующие подходы упражнения; у подхода, к которому вернулись «назад», — только на него.
    /// `exerciseId` — ключ упражнения (`PlanStep.weightKey`).
    case setWeight(exerciseId: String, kg: Double)
    /// «Сумма»: перейти к другому упражнению, не закончив это (`PlanStep.id`). Набранное у обоих остаётся.
    case goTo(stepId: String)
}

/// Отпечаток плана: устройство с другим планом не вправе решать, что тренировка пройдена.
public func planStamp(_ plan: [PlanStep]) -> String { "\(plan.count)|\(plan.first?.id ?? "")|\(plan.last?.id ?? "")" }

/// Событие журнала. `id` — идемпотентность, `seq` — порядок, нумерует основное устройство.
public struct Event: Sendable, Equatable {
    public let id: UUID
    public let seq: Int
    public let at: Date
    public let kind: EventKind
    /// Тренировка, к которой относится событие. Новая тренировка — новый идентификатор.
    public let workout: UUID

    /// Только у «старт»: отпечаток плана, по которому начали (см. `planStamp`).
    public let plan: String?

    public init(id: UUID, seq: Int, at: Date, kind: EventKind, workout: UUID = UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)), plan: String? = nil) {
        self.plan = plan
        self.id = id; self.seq = seq; self.at = at; self.kind = kind; self.workout = workout
    }
}

public enum Status: Sendable, Equatable {
    case idle, running, paused
    case finished      // терминальное: показан итог
    case discarded     // терминальное: выход без записи
    case closed        // итог закрыт кнопкой «Готово»
}

/// Фаза текущего шага.
public enum StepPhase: Sendable, Equatable { case none, intro, exercise, rest, done }

/// Настройки, влияющие на ход тренировки (не на журнал).
public struct RunOptions: Sendable, Equatable {
    /// Повторы в основной части уходят сами по расчётному времени (иначе ждут отметки).
    public var autoRest = false
    /// Общий отдых «у всех N секунд» для основной части.
    public var restOverride: Int?
    /// Отдых между кругами.
    public var cycleRestOverride: Int?
    /// Множитель времени на повтор от сложности тренировки.
    public var difficultyFactor = 1.0
    public enum Format: Sendable, Equatable { case standard, emom, tabata }
    /// EMOM: подход с началом каждой минуты. Табата: отдых всегда 10 с.
    public var format: Format = .standard
    /// Запоминать, сколько реально ушло на упражнение, и подстраивать следующий круг.
    public var adaptiveTime = false
    /// Темп человека: уровень, вес, частота занятий, запомненное время по упражнениям.
    public var pace = PaceProfile()
    public init(autoRest: Bool = false, restOverride: Int? = nil, cycleRestOverride: Int? = nil, difficultyFactor: Double = 1.0,
                format: Format = .standard, adaptiveTime: Bool = false) {
        self.autoRest = autoRest; self.restOverride = restOverride
        self.cycleRestOverride = cycleRestOverride; self.difficultyFactor = difficultyFactor
        self.format = format; self.adaptiveTime = adaptiveTime
    }
}

/// Темп, выученный по упражнению: секунд на повтор, усреднённо по последним подходам.
public struct LearnedPace: Sendable, Equatable, Codable {
    public var secPerRep: Double
    public var samples: Int
    public init(secPerRep: Double, samples: Int) { self.secPerRep = secPerRep; self.samples = samples }
    /// Окно усреднения: 6–7 подходов выравнивают оценку; один замер накопленное не перебивает.
    static let window = 7
    public mutating func add(_ sample: Double) {
        if samples == 0 { secPerRep = sample; samples = 1; return }
        let n = Double(min(samples, Self.window - 1))
        secPerRep = (secPerRep * n + sample) / (n + 1)
        samples = min(samples + 1, Self.window)
    }
}

/// Кто занимается: от этого зависит время подхода. Без данных все множители равны единице.
public struct PaceProfile: Sendable, Equatable {
    public enum Level: Sendable, Equatable { case beginner, intermediate, advanced }
    public var level: Level = .intermediate
    /// Индекс массы тела (из роста и веса профиля или умных весов); nil — неизвестен.
    public var bmi: Double?
    /// Сколько тренировок за последние 8 недель; nil — неизвестно. Перерыв (в том числе отпуск) не прощается.
    public var sessionsLast8Weeks: Int?
    public var learned: [String: LearnedPace] = [:]
    public init() {}

    var levelFactor: Double { switch level { case .beginner: return 1.25; case .intermediate: return 1.0; case .advanced: return 0.9 } }
    /// До индекса 25 влияния нет; дальше +2% на единицу, не больше +30%.
    var bodyFactor: Double { guard let b = bmi, b > 25 else { return 1 }; return 1 + min(0.3, (b - 25) * 0.02) }
    var frequencyFactor: Double { guard let n = sessionsLast8Weeks else { return 1 }; return n < 8 ? 1.1 : n >= 24 ? 0.95 : 1 }
    public var factor: Double { levelFactor * bodyFactor * frequencyFactor }
}

/// Итог одного выполненного шага.
public struct StepResult: Sendable, Equatable {
    public let id: String
    public let name: String
    public let phase: PlanStep.Phase
    /// Повторения: отмеченные человеком, иначе по плану. Для шагов по времени — 0.
    public let reps: Int
    public let seconds: Int
    /// Пропущено, а не сделано: в итог и историю не идёт.
    public let skipped: Bool
    /// Номер круга (подхода плана) и момент окончания шага, секунд активного времени от старта.
    public let round: Int
    public let endedAt: Int
    /// 2 — повторы на каждую сторону: `reps` на одну, в итог и историю идут обе.
    public var sides: Int = 1
    /// Правая сторона, если сделано не столько же, сколько на левую (`reps`); nil — поровну.
    public var right: Int?
    /// Вес снаряда, кг, который стоял при отметке; nil — в журнале его нет.
    public var weightKg: Double?
    public var totalReps: Int { sides == 2 ? reps + (right ?? reps) : reps * sides }
    public init(id: String, name: String, phase: PlanStep.Phase, reps: Int, seconds: Int, skipped: Bool = false, round: Int = 1, endedAt: Int = 0) {
        self.id = id; self.name = name; self.phase = phase; self.reps = reps; self.seconds = seconds; self.skipped = skipped
        self.round = round; self.endedAt = endedAt
    }
}

/// Итог тренировки: в списке только основные упражнения; разминка и заминка остаются в общем времени.
public struct Summary: Sendable, Equatable {
    public var duration: TimeInterval = 0
    public var main: [StepResult] = []
    /// Время каждого круга основной части, секунд, с отдыхом между упражнениями. Пусто, если круг один.
    public var rounds: [Int] = []
}

public struct WorkoutState: Sendable, Equatable {
    public init() {}
    /// Когда кончился последний шаг плана (тренировка ещё не записана как завершённая).
    public internal(set) var planEndedAt: Date?
    /// Текущая фаза наступила от действия человека («сделал», «пропустить»), а не по таймеру.
    public internal(set) var byHand = false
    /// Тренировка записана завершённой потому, что план пройден до конца.
    public internal(set) var finishedByPlan = false
    public internal(set) var status: Status = .idle
    public internal(set) var stepIndex = 0
    public internal(set) var completedSteps = 0
    public internal(set) var pausedTotal: TimeInterval = 0
    public internal(set) var activeElapsed: TimeInterval = 0
    /// Номер последнего принятого события журнала.
    public internal(set) var lastSeq = 0
    public internal(set) var phase: StepPhase = .none
    /// Остаток фазы, секунд. nil — таймера нет (ждём отметки или бег).
    public internal(set) var phaseRemaining: TimeInterval?
    /// Время подхода на повторах, секунд (расчётное). Есть всегда, даже без авто-перехода: по нему идёт отсчёт.
    public internal(set) var phaseAllowance: Int?
    /// Темп по упражнениям после этого занятия (с тем, что было до него): сохранять по человеку.
    public internal(set) var learnedPace: [String: LearnedPace] = [:]
    /// Слишком долго на упражнении, которое ждёт отметки: вероятно, не начал и отвлёкся — пора на паузу.
    public internal(set) var idleSuspected = false
    /// Сколько идёт текущая фаза, без пауз: фактическое время подхода.
    public internal(set) var phaseElapsed: TimeInterval = 0
    /// Сколько примерно осталось до конца тренировки, секунд; nil — неизвестно («Сумма»).
    public internal(set) var secondsLeft: Int?
    /// После отдыха снова тот же шаг (объём ещё не набран).
    public internal(set) var repeatsStep = false
    /// Сумма повторов по накопительной цели текущего шага.
    public internal(set) var targetDone = 0
    /// Повторы шагов впереди, выставленные руками: номер шага плана → повторы.
    public internal(set) var repsOverrides: [Int: Int] = [:]
    public internal(set) var results: [StepResult] = []
    /// Вес снаряда по упражнениям (`PlanStep.weightKey`), выставленный в этой тренировке на любом устройстве.
    public internal(set) var weights: [String: Double] = [:]
    /// Вернулись «назад»: уже записанный подход на экране, его можно поправить. Отсчёт стоит.
    public internal(set) var revisit: StepResult?
    /// Номер этой записи в `results`.
    public internal(set) var revisitIndex: Int?
    /// Сколько упражнений пропущено.
    public internal(set) var skippedCount = 0
    /// План с учётом правок по ходу занятия.
    public internal(set) var plan: [PlanStep] = []
    /// «Отдых у всех», выставленный правкой; nil — отдых как в плане.
    public internal(set) var restAll: Int?
    /// Отдых между кругами, выставленный правкой; nil — как в плане.
    public internal(set) var cycleRestAll: Int?
    /// Отдых между оставшимися кругами, секунд; nil — кругов впереди нет.
    public internal(set) var cycleRestNow: Int?
    public var summary: Summary {
        var merged: [StepResult] = []
        for var r in results where r.phase == .main && !r.skipped {
            r = StepResult(id: r.id, name: r.name, phase: r.phase, reps: r.totalReps, seconds: r.seconds, skipped: r.skipped, round: r.round, endedAt: r.endedAt)
            if let i = merged.firstIndex(where: { $0.id == r.id }) {
                let o = merged[i]
                merged[i] = StepResult(id: o.id, name: o.name, phase: o.phase, reps: o.reps + r.reps, seconds: o.seconds + r.seconds)
            } else { merged.append(r) }
        }
        var ends: [Int: Int] = [:]
        for r in results where r.phase == .main { ends[r.round] = max(ends[r.round] ?? 0, r.endedAt) }
        var prev = results.last(where: { $0.phase == .warmup })?.endedAt ?? 0
        var rounds: [Int] = []
        for k in ends.keys.sorted() { rounds.append(max(0, ends[k]! - prev)); prev = ends[k]! }
        return Summary(duration: activeElapsed.rounded(), main: merged, rounds: rounds.count > 1 ? rounds : [])
    }

    /// И-1: сеанс HealthKit жив ⇔ running или paused.
    public var needsHealthSession: Bool { status == .running || status == .paused }
    /// И-5: итог держится, пока человек не нажмёт «Готово».
    /// Сколько раз законченную тренировку продолжали.
    public var reopened = 0
    public var showsSummary: Bool { status == .finished }
    public var isTerminal: Bool { status == .finished || status == .discarded || status == .closed }
}
