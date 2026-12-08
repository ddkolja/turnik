import Foundation

// План без сети. Сервер собирает план из карточки тренировки и выбранных наборов разминки и заминки;
// здесь то же самое из запаса на устройстве. Работаем с JSON как есть, чтобы не терять поля, о которых движок не знает.

private func object(_ d: Data?) -> [String: Any]? {
    d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
}
private func exerciseID(_ item: [String: Any]) -> String { (item["exercise"] as? [String: Any])?["id"] as? String ?? "" }

/// Набор разминки или заминки из ответа «план для старта» — чтобы потом подставить его в любую тренировку.
public func offlineSet(plan: Data, phase: PlanStep.Phase) -> Data? {
    guard phase != .main, let o = object(plan) else { return nil }
    let warm = phase == .warmup
    guard let items = o[warm ? "warmupItems" : "cooldownItems"] as? [[String: Any]], !items.isEmpty else { return nil }
    let set: [String: Any] = ["name": o[warm ? "warmupName" : "cooldownName"] as? String ?? "", "items": items]
    return try? JSONSerialization.data(withJSONObject: set)
}

/// `base` — любой сохранённый план этой тренировки (или её карточка). `warmup` и `cooldown` — наборы, nil — без них.
/// `card` — карточка с правками человека: круги и список основной части берутся из неё.
public func offlinePlan(base: Data, warmup: Data?, cooldown: Data?, card: Data? = nil) -> Data? {
    guard var plan = object(base), var main = plan["main"] as? [[String: Any]] else { return nil }
    if let c = object(card), let edited = c["main"] as? [[String: Any]] {
        let known = Dictionary(main.map { (exerciseID($0), $0["exercise"]) }, uniquingKeysWith: { a, _ in a })
        main = edited.map { item in
            var item = item
            if let full = known[exerciseID(item)] ?? nil { item["exercise"] = full }
            return item
        }
        if let cycles = c["cycles"] as? Int { plan["cycles"] = cycles }
    }
    plan["main"] = main
    let warm = object(warmup), cool = object(cooldown)
    let warmItems = warm?["items"] as? [[String: Any]] ?? []
    let done = Set(warmItems.map(exerciseID))
    let coolItems = (cool?["items"] as? [[String: Any]] ?? []).filter { !done.contains(exerciseID($0)) }
    plan["warmupItems"] = warmItems
    plan["cooldownItems"] = coolItems
    plan["warmupName"] = warmItems.isEmpty ? "" : (warm?["name"] as? String ?? "")
    plan["cooldownName"] = coolItems.isEmpty ? "" : (cool?["name"] as? String ?? "")
    return try? JSONSerialization.data(withJSONObject: plan)
}

/// Есть ли связь с сервером, судя по ответу (`nil` — ответа нет). Третьего состояния нет: сломанный сервер — тоже «нет связи».
public func serverReachable(status: Int?) -> Bool { status.map { $0 < 500 } ?? false }
