/// Соседние строки с одним ключом — вместе: лесенка «подтягивания 2, 3, 4 … 2» это одно упражнение, а не семнадцать.
public func consecutiveRuns<T, K: Equatable>(_ items: [T], by key: (T) -> K) -> [[T]] {
    var out: [[T]] = []
    for it in items {
        if let last = out.last?.last, key(last) == key(it) { out[out.count - 1].append(it) } else { out.append([it]) }
    }
    return out
}
