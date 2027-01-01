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

/// Ответ сервера «запас пачкой», разобранный на файлы: карточки, планы и наборы разминок и заминок.
public struct OfflineBundle {
    public var workouts: [(id: String, card: Data, plan: Data)] = []
    public var sets: [(id: String, phase: PlanStep.Phase, data: Data)] = []
}

public func offlineBundle(_ data: Data) -> OfflineBundle {
    var out = OfflineBundle()
    guard let o = object(data) else { return out }
    for w in o["workouts"] as? [[String: Any]] ?? [] {
        guard let c = w["card"] as? [String: Any], let p = w["plan"] as? [String: Any], let id = c["workoutId"] as? String,
              let card = try? JSONSerialization.data(withJSONObject: c), let plan = try? JSONSerialization.data(withJSONObject: p) else { continue }
        out.workouts.append((id, card, plan))
    }
    for s in o["sets"] as? [[String: Any]] ?? [] {
        guard let id = s["id"] as? String, let items = s["items"] as? [[String: Any]], !items.isEmpty,
              let set = try? JSONSerialization.data(withJSONObject: ["name": s["name"] as? String ?? "", "items": items]) else { continue }
        switch s["type"] as? String {
        case "WARMUP": out.sets.append((id, .warmup, set))
        case "COOLDOWN": out.sets.append((id, .cooldown, set))
        default: continue
        }
    }
    return out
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
        for k in ["cycles", "format", "cycleRestSec", "cycleRestExact", "toMax"] { if let v = c[k] { plan[k] = v } }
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
