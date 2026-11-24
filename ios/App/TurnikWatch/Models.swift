import Foundation

/// Один шаг тренировки в том виде, в каком его отдаёт сервер.
struct Step: Codable, Identifiable, Hashable {
    let id: String
    let exerciseId: String
    let name: String
    let phase: String
    let round: Int
    let totalRounds: Int
    let isTime: Bool
    let seconds: Int
    let reps: Int
    let restSec: Int
    let perSide: Bool
    let openEnded: Bool

    var phaseTitle: String {
        switch phase {
        case "WARMUP": return "Разминка"
        case "COOLDOWN": return "Заминка"
        default: return totalRounds > 1 ? "Круг \(round) из \(totalRounds)" : "Основная"
        }
    }
}

struct WorkoutDetail: Codable {
    let id: String
    let name: String
    let rounds: Int
    let cycleRestSec: Int
    let steps: [Step]
    /// Сколько упражнений в разминке и заминке и какой сейчас общий отдых —
    /// те же цифры, что показывает экран тренировки на телефоне
    let warmupCount: Int?
    let cooldownCount: Int?
    let defaultRest: Int?
    /// Формат тренировки и всё, что от него зависит
    let format: String?
    let windowSec: Int?
    let mainStart: Int?
    /// Практика — сессия без тренировки: в историю пишется, в серию дней нет
    let isRoutine: Bool?
    let routineType: String?
}

struct WorkoutRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let minutes: Int
    let cycles: Int
    let difficulty: Int
    let format: String
    let muscle: String
    let place: String
    let exercises: Int
    /// Раздел каталога — тот же, что на телефоне
    let categoryId: String?
    /// В избранном и «моя» приходят только с пропуском часов — без него их просто нет
    let favorite: Bool?
    let mine: Bool?
}

struct CategoryRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    /// Сколько тренировок в разделе — считает сервер по всему каталогу
    var count: Int? = nil
}

struct WorkoutList: Codable {
    let workouts: [WorkoutRow]
    let categories: [CategoryRow]?
}

enum Api {
    static let base = "https://turnik.dieza.net"

    /// Каталог для часов. `cat` — раздел: сервер отдаёт тренировки именно его,
    /// иначе на часах виден только огрызок каталога.
    static func catalog(cat: String = "") async throws -> WorkoutList {
        // С пропуском приходят ещё свои тренировки и отметки избранного
        let q = cat.isEmpty ? "" : "?cat=\(cat.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
        var r = URLRequest(url: URL(string: "\(base)/api/watch/workouts\(q)")!)
        r.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        if let token = WatchSession.shared.token {
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        // СВЯЗЬ ЕСТЬ — БЕРЁМ СВЕЖЕЕ И КЛАДЁМ В ЗАПАС. Нет — отдаём то, что лежит на часах.
        // Иначе без интернета каталог на часах пуст и заниматься нечем.
        let key = "catalog_" + (cat.isEmpty ? "all" : cat)
        do {
            let (data, _) = try await URLSession.shared.data(for: r)
            let list = try JSONDecoder().decode(WorkoutList.self, from: data)
            WatchStore.save(data, as: key)
            return list
        } catch {
            if let d = WatchStore.load(key), let list = try? JSONDecoder().decode(WorkoutList.self, from: d) {
                return list
            }
            throw error
        }
    }

    static func workout(_ id: String, warmupId: String = "", cooldownId: String = "",
                        rounds: Int? = nil, rest: Int? = nil, format: String? = nil) async throws -> WorkoutDetail {
        var q = "?warmupId=\(warmupId)&cooldownId=\(cooldownId)"
        if let rounds { q += "&rounds=\(rounds)" }
        if let rest { q += "&rest=\(rest)" }
        if let format, !format.isEmpty { q += "&format=\(format)" }
        var r = URLRequest(url: URL(string: "\(base)/api/watch/workouts/\(id)\(q)")!)
        r.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        if let token = WatchSession.shared.token {
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        // Та же работа и для самой тренировки: открытая хоть раз — остаётся на часах
        let key = "workout_\(id)_\(warmupId)_\(cooldownId)_\(rounds ?? -1)_\(rest ?? -1)_\(format ?? "")"
        do {
            let (data, _) = try await URLSession.shared.data(for: r)
            let detail = try JSONDecoder().decode(WorkoutDetail.self, from: data)
            WatchStore.save(data, as: key)
            return detail
        } catch {
            if let d = WatchStore.load(key), let detail = try? JSONDecoder().decode(WorkoutDetail.self, from: d) {
                return detail
            }
            throw error
        }
    }
}

/// Что человек сделал по каждому упражнению — копится за тренировку.
struct DoneEntry: Identifiable {
    let id = UUID()
    let stepId: String
    let exerciseId: String
    let name: String
    let reps: Int
    let seconds: Int
    let skipped: Bool
}

// ── История ────────────────────────────────────────────────────────────────
struct HistoryRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let format: String
    let date: String
    let minutes: Int
    let calories: Int
    let exercises: Int
}
private struct HistoryList: Codable { let items: [HistoryRow] }

struct HistoryItem: Codable, Hashable {
    let name: String
    let sets: Int
    let reps: Int
    let seconds: Int
    let skipped: Bool
}
struct HistoryDetail: Codable {
    let id: String
    let name: String
    let date: String
    let minutes: Int
    let calories: Int
    let xp: Int
    let items: [HistoryItem]
}

// ── Практики, упражнения, программы ────────────────────────────────────────
struct RoutineRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let type: String
    let minutes: Int
    let exercises: Int
}
private struct RoutineList: Codable { let items: [RoutineRow] }

struct ExerciseRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let muscle: String
    let isTime: Bool
    let hint: String
}
private struct ExerciseList: Codable { let items: [ExerciseRow] }

struct PlanRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let weeks: Int
    let difficulty: Int
    let hint: String
}
private struct PlanList: Codable { let items: [PlanRow] }

/// Программа по неделям и дням — как на телефоне
struct PlanDetail: Codable {
    let id: String
    let name: String
    let weeks: [PlanWeek]
}
struct PlanWeek: Codable, Identifiable, Hashable {
    var id: Int { number }
    let number: Int
    let days: [PlanDay]
}
struct PlanDay: Codable, Identifiable, Hashable {
    var id: Int { number }
    let number: Int
    let rest: Bool
    let workout: WorkoutRow?
}

extension Api {
    /// Запрос без кэша: старые ответы прятали новые разделы и тренировки.
    static func fresh(_ path: String) -> URLRequest {
        var r = URLRequest(url: URL(string: "\(base)\(path)")!)
        r.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return r
    }

    private static func authed(_ path: String) -> URLRequest? {
        guard let token = WatchSession.shared.token else { return nil }
        var r = URLRequest(url: URL(string: "\(base)\(path)")!)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return r
    }

    static func history() async throws -> [HistoryRow] {
        guard let req = authed("/api/watch/history") else { return [] }
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(HistoryList.self, from: data).items
    }

    static func historyItem(_ id: String) async throws -> HistoryDetail? {
        guard let req = authed("/api/watch/history/\(id)") else { return nil }
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(HistoryDetail.self, from: data)
    }

    /// Состав практики — чтобы её можно было пройти прямо с часов
    static func routine(_ id: String) async throws -> WorkoutDetail {
        let (data, _) = try await URLSession.shared.data(for: fresh("/api/watch/routines/\(id)"))
        return try JSONDecoder().decode(WorkoutDetail.self, from: data)
    }

    static func routines(type: String? = nil) async throws -> [RoutineRow] {
        let q = type.map { "?type=\($0)" } ?? ""
        let (data, _) = try await URLSession.shared.data(for: fresh("/api/watch/routines\(q)"))
        return try JSONDecoder().decode(RoutineList.self, from: data).items
    }

    static func exercises(_ q: String = "") async throws -> [ExerciseRow] {
        let esc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let (data, _) = try await URLSession.shared.data(for: fresh("/api/watch/exercises?q=\(esc)"))
        return try JSONDecoder().decode(ExerciseList.self, from: data).items
    }

    /// Звёздочка: тот же список избранного, что и на телефоне
    @discardableResult
    static func toggleFavorite(_ workoutId: String) async -> Bool? {
        guard var req = authed("/api/watch/favorite") else { return nil }
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["workoutId": workoutId])
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return o["favorited"] as? Bool
    }

    static func plan(_ id: String) async throws -> PlanDetail {
        let (data, _) = try await URLSession.shared.data(for: fresh("/api/watch/plans/\(id)"))
        return try JSONDecoder().decode(PlanDetail.self, from: data)
    }

    static func plans() async throws -> [PlanRow] {
        let (data, _) = try await URLSession.shared.data(for: fresh("/api/watch/plans"))
        return try JSONDecoder().decode(PlanList.self, from: data).items
    }
}
