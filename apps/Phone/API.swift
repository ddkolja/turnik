import Foundation
import Security
import TurnikEngine

struct WorkoutRow: Decodable, Identifiable, Hashable {
    let id: String
    let slug: String
    let nameRu: String
    let difficulty: Int
    let durationMinutes: Int
    let workoutType: String
    let own: Bool   // тренировка моя: её можно править и удалять
    let imageUrl: String
    let descriptionRu: String
    let cycles: Int
    let mainCount: Int

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = try c.decode(String.self, forKey: .id); slug = try c.decode(String.self, forKey: .slug); nameRu = try c.decode(String.self, forKey: .nameRu)
        difficulty = try c.decode(Int.self, forKey: .difficulty); durationMinutes = try c.decode(Int.self, forKey: .durationMinutes)
        workoutType = try c.decode(String.self, forKey: .workoutType); own = try c.decode(Bool.self, forKey: .own)
        imageUrl = (try? c.decode(String.self, forKey: .imageUrl)) ?? ""; descriptionRu = (try? c.decode(String.self, forKey: .descriptionRu)) ?? ""
        cycles = (try? c.decode(Int.self, forKey: .cycles)) ?? 1; mainCount = (try? c.decode(Int.self, forKey: .mainCount)) ?? 0
    }
    private enum K: String, CodingKey { case id, slug, nameRu, difficulty, durationMinutes, workoutType, own, imageUrl, descriptionRu, cycles, mainCount }
}

extension Notification.Name {
    /// Сервер не принял токен (отозван, учётки нет): надо войти заново.
    static let turnikUnauthorized = Notification.Name("turnik.unauthorized")
}

struct APIError: LocalizedError {
    let status: Int, message: String
    var errorDescription: String? { message }
}

final class API: @unchecked Sendable {
    static let shared = API()
    /// Адрес сервера: ключ TurnikServerURL в Info.plist (для отладки — локальный сервер).
    var base: URL { URL(string: (Bundle.main.object(forInfoDictionaryKey: "TurnikServerURL") as? String) ?? "http://127.0.0.1:8080")! }

    private func call(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        // не appendingPathComponent: он экранирует «?»
        var r = URLRequest(url: URL(string: path, relativeTo: base)!.absoluteURL); r.httpMethod = method; r.httpBody = body
        r.timeoutInterval = 15
        if body != nil { r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let t = TokenStore.token { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        r.setValue(AppLang.code, forHTTPHeaderField: "X-Locale")
        let (d, code) = try await OfflineStore.data(for: r, path: path)
        guard (200..<300).contains(code) else {
            if code == 401, TokenStore.token != nil, !path.hasPrefix("v1/auth/") {
                TokenStore.token = nil
                NotificationCenter.default.post(name: .turnikUnauthorized, object: nil)
            }
            let msg = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["error"] as? String ?? "HTTP \(code)"
            throw APIError(status: code, message: msg)
        }
        return d
    }

    func login(email: String, password: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        let d = try await call("POST", "v1/auth/login", body: body)
        guard let t = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["token"] as? String else { throw APIError(status: 0, message: tr("нет токена в ответе")) }
        TokenStore.token = t
    }

    func register(displayName: String, email: String, password: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["displayName": displayName, "email": email, "password": password])
        let d = try await call("POST", "v1/auth/register", body: body)
        guard let t = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["token"] as? String else { throw APIError(status: 0, message: tr("нет токена в ответе")) }
        TokenStore.token = t
    }

    /// Какие входы включены на сервере.
    struct AuthConfig { var telegramBotId = "", appleNative = false }
    func authConfig() async -> AuthConfig {
        guard let d = try? await call("GET", "v1/auth/config"), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return AuthConfig() }
        return AuthConfig(telegramBotId: j["telegramBotId"] as? String ?? "", appleNative: j["appleNative"] as? Bool ?? false)
    }

    private func storeToken(_ d: Data) throws {
        guard let t = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["token"] as? String else { throw APIError(status: 0, message: tr("нет токена в ответе")) }
        TokenStore.token = t
    }

    /// Вход через Apple: identityToken из iOS; имя Apple отдаёт только при первом входе.
    func loginApple(identityToken: String, givenName: String?, familyName: String?) async throws {
        var b: [String: String] = ["identityToken": identityToken]
        if let g = givenName { b["givenName"] = g }
        if let f = familyName { b["familyName"] = f }
        try storeToken(try await call("POST", "v1/auth/apple", body: try JSONSerialization.data(withJSONObject: b)))
    }

    /// Вход через Telegram: подписанные поля из ответа Telegram (подпись проверяет сервер).
    func loginTelegram(json: Data) async throws {
        try storeToken(try await call("POST", "v1/auth/telegram", body: json))
    }

    func get(_ path: String) async throws -> Data { try await call("GET", path) }
    func send(_ method: String, _ path: String, body: Data?) async throws -> Data { try await call(method, path, body: body) }

    func workouts() async throws -> [WorkoutRow] {
        try JSONDecoder().decode([WorkoutRow].self, from: try await call("GET", "v1/workouts"))
    }

    /// Карточка тренировки: что в ней, какие разминка и заминка выбраны (с учётом профиля и сохранённых версий).
    func cardData(id: String) async throws -> Data { try await call("GET", "v1/workouts/\(id)/card") }
    /// План для старта с выбранными разминкой и заминкой (`none` — без неё, либо id набора).
    func startPlanData(id: String, warmup: String, cooldown: String, card: Data? = nil) async throws -> Data {
        try await OfflineStore.startPlan(workout: id, warmup: warmup, cooldown: cooldown, card: card) {
            try await call("GET", "v1/workouts/\(id)/start?warmup=\(warmup)&cooldown=\(cooldown)")
        }
    }

    /// Пачка тренировок для запаса без сети; `sets` — вместе со всеми наборами разминок и заминок.
    func offlineBundle(ids: [String], sets: Bool) async throws -> Data {
        try await call("POST", "v1/workouts/offline", body: try JSONSerialization.data(withJSONObject: ["ids": ids, "sets": sets]))
    }

    /// «Вернуть оригинал»: удалить свою версию.
    func resetVersion(id: String) async throws { _ = try await call("DELETE", "v1/workouts/\(id)/version") }

    /// Сырой JSON входа плана: его же получат часы.
    func planData(id: String) async throws -> Data { try await call("GET", "v1/workouts/\(id)/plan") }

    func exercises() async throws -> [ExerciseRow] { try JSONDecoder().decode([ExerciseRow].self, from: try await call("GET", "v1/exercises")) }
    func workout(id: String) async throws -> WorkoutDetail { try JSONDecoder().decode(WorkoutDetail.self, from: try await call("GET", "v1/workouts/\(id)")) }
    @discardableResult
    func createWorkout(body: Data) async throws -> String {
        let d = try await call("POST", "v1/workouts", body: body)
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["id"] as? String ?? ""
    }
    func updateWorkout(id: String, body: Data) async throws { _ = try await call("PUT", "v1/workouts/\(id)", body: body) }
    /// Личная копия любой доступной тренировки (чужую и системную править нельзя, копию — можно).
    func copyWorkout(id: String, card: CardData) async throws -> String {
        let d = try await workout(id: id)
        let main: [[String: Any]] = card.main.map { i in
            var r: [String: Any] = ["exerciseId": i.exercise.id, "phase": "MAIN", "sets": max(1, i.sets ?? 1), "restSec": i.restSec ?? 0]
            if let v = i.roundNo { r["roundNo"] = v }
            if i.isTime { r["durationSec"] = max(1, i.durationSec ?? 30) } else if let v = i.reps, v > 0 { r["reps"] = v }
            return r
        }
        let rest: [[String: Any]] = d.items.filter { $0.phase != "MAIN" }.map { i in
            var r: [String: Any] = ["exerciseId": i.exerciseId, "phase": i.phase]
            // Ноль в каталоге значит «не задано»; сервер его не принимает.
            for (k, v) in [("sets", i.sets), ("reps", i.reps), ("durationSec", i.durationSec)] { if let v, v > 0 { r[k] = v } }
            if let v = i.restSec { r["restSec"] = v }
            return r
        }
        let body = try JSONSerialization.data(withJSONObject: ["name": String(d.name.prefix(90)) + tr(" (копия)"), "cycles": card.cycles, "cycleRestSec": card.cycleRestSec,
                                                                "restBetweenExerciseSec": d.restBetweenExerciseSec, "format": card.isMax && card.shape == "CIRCUIT" ? "MAX_REPS" : card.shape, "items": main + rest, "basedOnId": id])
        return try await createWorkout(body: body)
    }
    func deleteWorkout(id: String) async throws { _ = try await call("DELETE", "v1/workouts/\(id)") }

    func submit(_ body: Data) async throws { _ = try await call("POST", "v1/sync/sessions", body: body); await MainActor.run { NotificationCenter.default.post(name: Notification.Name("turnik.historyChanged"), object: nil) } }
}
