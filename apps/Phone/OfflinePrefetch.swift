import Foundation
import TurnikEngine

/// Запас на поездку (приказ 24.11.2026 — заниматься можно где угодно): весь каталог складывается на телефон заранее,
/// тихо и не чаще раза в сутки. Сначала избранное, сделанное и своё — их освежаем каждый раз, остальное раз в неделю.
@MainActor
enum OfflinePrefetch {
    private static let stamp = "offline.prefetched"
    private static var running = false
    private static let batch = 25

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
        let need = (first + all.map(\.id)).filter { id in
            guard seen.insert(id).inserted else { return false }
            guard !priority.contains(id), let age = OfflineStore.age("v1/workouts/\(id)/card") else { return true }
            return age >= 7 * 24 * 3600 || !OfflineStore.hasPlan(id)
        }
        // Пачками, а не по одной: сервер собирает пачку за столько же обращений к базе, сколько одну тренировку.
        for start in stride(from: 0, to: need.count, by: batch) {
            if TokenStore.token == nil { return }
            let ids = Array(need[start..<min(start + batch, need.count)])
            do { OfflineStore.keep(bundle: try await api.offlineBundle(ids: ids, sets: start == 0)) }
            catch is URLError { return }   // связь пропала — доберём в следующий раз
            catch { continue }
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stamp)
    }
}
