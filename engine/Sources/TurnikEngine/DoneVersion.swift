import Foundation

/// Тренировка, как её сделали: состав, порядок, числа, отдых, круги и вид. Уходит вместе с результатом
/// и становится своей версией — завтра карточка открывается такой же (владелец, 24.12.2026).
public struct DoneVersion: Encodable, Sendable, Equatable {
    public struct Item: Encodable, Sendable, Equatable {
        public var exerciseId: String
        public var sets: Int
        public var reps: Int?
        public var durationSec: Int?
        public var restSec: Int
        public var volume: Int?
        public var weightKg: Double?
        public var targetReps: Int?
        public var amrap: Bool?
        public var roundNo: Int?
    }
    public var cycles: Int
    public var cycleRestSec: Int?
    public var format: String?
    /// Тренировка идёт на максимум; числа в `items` при этом плановые, а не сделанные.
    public var toMax: Bool?
    public var items: [Item]
}

/// Версия по итогу занятия; nil — всё сделано как было записано, запоминать нечего.
/// Пропущенное и не начатое (закончил раньше) остаётся с прежними числами, а не стирается.
/// - Parameter weights: вес на каждый результат, по порядку `state.results`.
public func doneVersion(base: [PlanStep], state: WorkoutState, format: String, weights: [Double] = []) -> DoneVersion? {
    var plain = WorkoutState(); plain.plan = base
    guard let now = version(of: state, base: base, format: format, weights: weights),
          now != version(of: plain, base: base, format: format, weights: []) else { return nil }
    return now
}

/// То, что стоит в тренировке прямо сейчас, — для «Сохранить в тренировку» посреди занятия.
public func currentVersion(base: [PlanStep], state: WorkoutState, format: String, weights: [Double] = []) -> DoneVersion? {
    version(of: state, base: base, format: format, weights: weights)
}

private func version(of state: WorkoutState, base: [PlanStep], format: String, weights: [Double]) -> DoneVersion? {
    var main = state.plan.filter { $0.phase == .main }
    guard !main.isEmpty, main.allSatisfy({ !$0.exerciseId.isEmpty }) else { return nil }
    let bySets = main.last!.bySets
    guard !main.last!.isSum else { return nil }   // «Сумма» — не тренировка каталога
    let ownRounds = main.last!.ownRounds
    if bySets, main.contains(where: { !$0.bySets }) {
        // Начали кругами, продолжили подходами: сделанные круги — первые подходы тех же упражнений.
        var order: [String] = []
        for s in main where !order.contains(s.exerciseId) { order.append(s.exerciseId) }
        main = order.flatMap { ex in
            var n = 0
            return main.filter { $0.exerciseId == ex }.map { s in
                var x = s
                if x.side != .right { n += 1 }
                x.setIndex = 1; x.setNo = n; return x
            }
        }
    }

    // Строка тренировки = упражнение и его номер среди одинаковых в круге (в лесенках одно упражнение стоит несколько раз).
    struct Key: Hashable { let ex: String, n: Int, round: Int }
    var rounds: [Int: [(key: Key, steps: [PlanStep])]] = [:]
    var keyOf: [String: Key] = [:]
    for s in main {
        var list = rounds[s.setIndex] ?? []
        let continues = list.last.map { $0.steps.last!.exerciseId == s.exerciseId && (s.side == .right || (s.setNo ?? 1) > ($0.steps.last!.setNo ?? 1) && s.reps == $0.steps.last!.reps && s.duration == $0.steps.last!.duration) } ?? false
        if continues { list[list.count - 1].steps.append(s) }
        else { list.append((Key(ex: s.exerciseId, n: list.filter { $0.key.ex == s.exerciseId }.count, round: ownRounds ? s.setIndex : 0), [s])) }
        keyOf[s.id] = list.last!.key
        rounds[s.setIndex] = list
    }
    // Последний круг — уже со всеми заменами и перестановками; круги из разных упражнений запоминаются все.
    guard let last = rounds.keys.max(), let lastRows = rounds[last] else { return nil }
    let rows = ownRounds ? rounds.keys.sorted().flatMap { rounds[$0]! } : lastRows

    var best: [Key: Int] = [:], total: [Key: Int] = [:], weight: [Key: Double] = [:]
    for (i, r) in state.results.enumerated() where r.phase == .main && !r.skipped {
        guard let k = keyOf[r.id] else { continue }
        if r.reps > 0 { best[k] = max(best[k] ?? 0, r.reps); total[k, default: 0] += r.reps }
        if weights.indices.contains(i), weights[i] > 0 { weight[k] = weights[i] }
    }
    let known = Set(base.map(\.exerciseId))
    let items = rows.enumerated().map { n, row -> DoneVersion.Item in
        let s = row.steps[0], end = row.steps.last!
        var it = DoneVersion.Item(exerciseId: s.exerciseId, sets: 1, restSec: end.restUser ? end.restSec : state.restAll ?? end.restSec)
        // После последнего упражнения последнего круга отдыха нет — это не настройка упражнения.
        if n == rows.count - 1, let same = base.last(where: { $0.phase == .main && $0.exerciseId == s.exerciseId }) { it.restSec = same.restSec }
        let planWeight = s.planWeightKg > 0 ? s.planWeightKg : nil
        it.weightKg = weight[row.key] ?? planWeight
        if s.amrap { it.amrap = true }
        if ownRounds { it.roundNo = s.setIndex }
        if s.type == .time {
            it.sets = bySets ? row.steps.filter { $0.side != .right }.count : s.setsTotal ?? 1; it.durationSec = s.duration
        } else {
            it.sets = bySets ? row.steps.count : s.setsTotal ?? 1; it.targetReps = s.isLadder ? nil : s.targetReps
            if !s.noPlannedReps { 
                // На максимум: в тренировке остаются плановые числа, сделанное — только в истории.
                if s.isLadder { it.reps = s.targetReps ?? s.reps }   // ступень остаётся такой, как задумана
                else if s.toMax { it.reps = base.first { $0.id == s.id }?.reps ?? s.reps }
                else { it.reps = s.targetReps == nil ? best[row.key] ?? s.reps : s.reps }
            }
        }
        return it
    }
    var cycleRest = state.cycleRestAll
    if cycleRest == nil, last > 1, let b = main.last(where: { $0.setIndex < last }) { cycleRest = b.restSec }
    let wasSets = ["SETS_REPS", "LADDER"].contains(format.uppercased())
    return DoneVersion(cycles: last, cycleRestSec: bySets ? nil : cycleRest, format: bySets == wasSets ? nil : (bySets ? "SETS_REPS" : "CIRCUIT"), toMax: main.last!.toMax ? true : nil, items: items)
}
