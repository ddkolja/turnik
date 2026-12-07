import Foundation
import TurnikEngine

/// Запас на поездку (приказ 24.11.2026 — заниматься можно где угодно): весь каталог складывается на телефон заранее,
/// тихо и не чаще раза в сутки. Сначала избранное, сделанное и своё — их освежаем каждый раз, остальное раз в неделю.
@MainActor
enum OfflinePrefetch {
    private static let stamp = "offline.prefetched"
    private static var running = false

    static func run(after delay: Duration = .seconds(10)) async {
        guard !running, TokenStore.token != nil,
              Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: stamp) > 24 * 3600 else { return }
        running = true; defer { running = false }
        try? await Task.sleep(for: delay)   // сперва пусть загрузится то, что человек открыл
        let api = API.shared
        guard let all = try? await api.searchWorkouts(WorkoutFilterState()) else { return }
        _ = try? await api.me()
        _ = try? await api.filterOptions()
        _ = await api.exerciseCatalogCached()
        _ = try? await api.workouts()
        var first = (try? await api.favoriteIDs("workouts")) ?? []
        first += (try? await api.history())?.compactMap(\.workoutId) ?? []
        first += all.filter(\.own).map(\.id)
        let priority = Set(first)
        var seen = Set<String>()
        for id in first + all.map(\.id) where seen.insert(id).inserted {
            if TokenStore.token == nil { return }
            let age = OfflineStore.age("v1/workouts/\(id)/card")
            if !priority.contains(id), let age, age < 7 * 24 * 3600, OfflineStore.hasPlan(id) { continue }
            do { try await keep(id) }
            catch is URLError { return }   // связь пропала — доберём в следующий раз
            catch { continue }
            try? await Task.sleep(for: .milliseconds(100))
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stamp)
    }

    private static func keep(_ id: String) async throws {
        let card = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: id))
        func pick(_ p: CardPhase) -> String { (!p.include || p.selected == nil) ? "none" : p.selected! }
        _ = try await API.shared.startPlanData(id: id, warmup: pick(card.warmup), cooldown: pick(card.cooldown))
        // Наборы одни на весь каталог: каждый берём один раз.
        for o in card.warmup.options where !OfflineStore.hasSet(.warmup, o.id) { _ = try await API.shared.startPlanData(id: id, warmup: o.id, cooldown: "none") }
        for o in card.cooldown.options where !OfflineStore.hasSet(.cooldown, o.id) { _ = try await API.shared.startPlanData(id: id, warmup: "none", cooldown: o.id) }
    }
}
