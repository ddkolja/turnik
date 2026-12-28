import Foundation

/// Упражнение сделанной тренировки: числа по кругам (или подходам). Ноль — в этом круге его не делали.
public struct DoneLine: Sendable, Equatable, Identifiable {
    public var id: String
    public var exerciseId: String?
    public var name: String
    public var reps: [Int]
    public var seconds: [Int]      // пусто или столько же, сколько reps
    public var weights: [Double]   // пусто или столько же, сколько reps
    public var skipped: Bool
    public init(id: String, exerciseId: String?, name: String, reps: [Int], seconds: [Int] = [], weights: [Double] = [], skipped: Bool = false) {
        self.id = id; self.exerciseId = exerciseId; self.name = name; self.reps = reps
        self.seconds = seconds; self.weights = weights; self.skipped = skipped
    }
    /// Упражнение на время: повторов нет, записаны секунды.
    public func isTimed(_ i: Int) -> Bool { i < seconds.count && i < reps.count && reps[i] == 0 && seconds[i] > 0 }
    public func amount(_ i: Int) -> Int { i >= reps.count ? 0 : isTimed(i) ? seconds[i] : reps[i] }
    public func weight(_ i: Int) -> Double { i < weights.count ? weights[i] : 0 }

    mutating func pad(to n: Int) {
        if reps.count < n { reps += Array(repeating: 0, count: n - reps.count) }
        if !seconds.isEmpty, seconds.count < reps.count { seconds += Array(repeating: 0, count: reps.count - seconds.count) }
        if !weights.isEmpty, weights.count < reps.count { weights += Array(repeating: 0, count: reps.count - weights.count) }
    }
    /// Только один круг из этой строки, остальные — нули.
    func only(_ i: Int) -> DoneLine {
        var l = self
        for k in l.reps.indices where k != i {
            l.reps[k] = 0
            if k < l.seconds.count { l.seconds[k] = 0 }
            if k < l.weights.count { l.weights[k] = 0 }
        }
        return l
    }
    mutating func clear(_ i: Int) {
        if i < reps.count { reps[i] = 0 }
        if i < seconds.count { seconds[i] = 0 }
        if i < weights.count { weights[i] = 0 }
    }
    var empty: Bool { reps.indices.allSatisfy { amount($0) == 0 } }
}

/// Один подход, как он прошёл на тренировке.
public struct RecordedSet: Sendable {
    public let reps, seconds: Int, kg: Double, skipped: Bool
    public init(reps: Int, seconds: Int, kg: Double, skipped: Bool) { self.reps = reps; self.seconds = seconds; self.kg = kg; self.skipped = skipped }
}

extension DoneLine {
    /// Строка записи из подходов по порядку: пропущенный — ноль на своём месте, пропущено всё — пустая строка с отметкой.
    public static func recorded(id: String, exerciseId: String?, name: String, sets: [RecordedSet]) -> DoneLine {
        if sets.allSatisfy(\.skipped) { return DoneLine(id: id, exerciseId: exerciseId, name: name, reps: [], skipped: true) }
        return DoneLine(id: id, exerciseId: exerciseId, name: name, reps: sets.map { $0.skipped ? 0 : $0.reps },
                        seconds: sets.map { $0.skipped ? 0 : $0.seconds }, weights: sets.map { $0.skipped ? 0 : $0.kg })
    }
}

public struct DoneRounds: Sendable, Equatable {
    public private(set) var all: [DoneLine]
    public init(_ lines: [DoneLine]) { all = lines }

    public var count: Int { max(1, all.map(\.reps.count).max() ?? 1) }
    /// Что показать в круге: сделанное в нём и пропущенное целиком (его можно отметить).
    public func lines(in round: Int) -> [DoneLine] { all.filter { $0.skipped || $0.amount(round) > 0 } }

    private func index(_ id: String) -> Int? { all.firstIndex { $0.id == id } }

    public mutating func setAmount(_ v: Int, of id: String, in round: Int) {
        guard let i = index(id), v >= 0 else { return }
        let timed = all[i].reps.indices.contains { all[i].isTimed($0) }
        all[i].pad(to: round + 1); all[i].skipped = false
        if timed, all[i].reps[round] == 0 { all[i].seconds[round] = v } else { all[i].reps[round] = v }
    }

    public mutating func setWeight(_ kg: Double, of id: String, in round: Int) {
        guard let i = index(id), kg >= 0 else { return }
        all[i].pad(to: round + 1)
        if all[i].weights.isEmpty { all[i].weights = Array(repeating: 0, count: all[i].reps.count) }
        all[i].weights[round] = kg
    }

    public mutating func remove(_ id: String, from round: Int) {
        guard let i = index(id) else { return }
        all[i].clear(round); all[i].skipped = false
        if all[i].empty { all.remove(at: i) }
    }

    /// `round == nil` — во всех кругах. В одном круге: прежнее упражнение остаётся в остальных.
    public mutating func replace(_ id: String, with exerciseId: String, name: String, in round: Int?) {
        guard let i = index(id) else { return }
        let l = all[i]
        let elsewhere = round.map { r in l.reps.indices.contains { $0 != r && l.amount($0) > 0 } } ?? false
        guard let round, elsewhere else {
            all[i].exerciseId = exerciseId; all[i].name = name
            return
        }
        var moved = l.only(round); moved.exerciseId = exerciseId; moved.name = name
        all[i].clear(round)
        // Уже есть строка этой замены, и круг в ней свободен — дописываем туда.
        if let j = all.indices.first(where: { $0 != i && all[$0].exerciseId == exerciseId && all[$0].amount(round) == 0 && !all[$0].skipped }) {
            all[j].pad(to: round + 1)
            all[j].reps[round] = moved.reps[round]
            if moved.weight(round) > 0 { setWeight(moved.weight(round), of: all[j].id, in: round) }
            if moved.isTimed(round) {
                if all[j].seconds.isEmpty { all[j].seconds = Array(repeating: 0, count: all[j].reps.count) }
                all[j].seconds[round] = moved.seconds[round]
            }
        } else {
            moved.id = "new-\(id)-\(round)-\(exerciseId)"
            all.insert(moved, at: i + 1)
        }
    }

    public mutating func add(id: String, exerciseId: String, name: String, amount: Int, in round: Int, timed: Bool = false) {
        var one = Array(repeating: 0, count: round + 1); one[round] = amount
        let none = Array(repeating: 0, count: round + 1)
        all.append(DoneLine(id: id, exerciseId: exerciseId, name: name, reps: timed ? none : one, seconds: timed ? one : []))
    }

    public mutating func move(_ id: String, by d: Int) {
        guard let i = index(id), all.indices.contains(i + d) else { return }
        all.swapAt(i, i + d)
    }
}
