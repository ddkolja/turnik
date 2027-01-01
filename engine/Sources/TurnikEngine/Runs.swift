/// Соседние строки с одним ключом — вместе: лесенка «подтягивания 2, 3, 4 … 2» это одно упражнение, а не семнадцать.
public func consecutiveRuns<T, K: Equatable>(_ items: [T], by key: (T) -> K) -> [[T]] {
    var out: [[T]] = []
    for it in items {
        if let last = out.last?.last, key(last) == key(it) { out[out.count - 1].append(it) } else { out.append([it]) }
    }
    return out
}

/// Круги строк после перестановки и удаления: строка внутри чужого круга становится его частью, номера идут подряд с единицы.
/// Меньше двух кругов — номеров нет.
public func settleRounds(_ rounds: [Int?]) -> [Int?] {
    guard !rounds.isEmpty, rounds.allSatisfy({ $0 != nil }) else { return rounds.map { _ in nil } }
    var r = rounds.map { $0! }
    for i in r.indices {
        let before = i > 0 ? r[i - 1] : nil, after = i + 1 < r.count ? r[i + 1] : nil
        if let before, let after, r[i] != before, r[i] != after, !(before < r[i] && r[i] < after) { r[i] = before }
        else if before == nil, let after, r[i] > after { r[i] = after }
        else if after == nil, let before, r[i] < before { r[i] = before }
    }
    var n = 0, last: Int?
    let out = r.map { v -> Int in if v != last { n += 1; last = v }; return n }
    return n > 1 ? out : rounds.map { _ in nil }
}
