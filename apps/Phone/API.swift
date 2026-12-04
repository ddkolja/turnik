import Foundation
import Security
import TurnikEngine

/// Токен входа в Keychain (не в UserDefaults).
enum TokenStore {
    private static var q: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "net.dieza.turnik2.token"] }
    static var token: String? {
        get {
            var r: AnyObject?
            var query = q; query[kSecReturnData as String] = true; query[kSecMatchLimit as String] = kSecMatchLimitOne
            guard SecItemCopyMatching(query as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
            return String(data: d, encoding: .utf8)
        }
        set {
            SecItemDelete(q as CFDictionary)
            guard let v = newValue, let d = v.data(using: .utf8) else { return }
            var add = q; add[kSecValueData as String] = d
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

struct WorkoutRow: Decodable, Identifiable, Hashable {
    let id: String
    let slug: String
    let nameRu: String
    let difficulty: Int
    let durationMinutes: Int
    let workoutType: String
    let own: Bool   // тренировка моя: её можно править и удалять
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
        let (d, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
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
    func startPlanData(id: String, warmup: String, cooldown: String) async throws -> Data {
        try await call("GET", "v1/workouts/\(id)/start?warmup=\(warmup)&cooldown=\(cooldown)")
    }

    /// Сохранить свою версию тренировки (круги, упражнения с подходами, повторами и отдыхом).
    func saveVersion(id: String, card: CardData) async throws {
        let items: [[String: Any]] = card.main.map { it in
            var d: [String: Any] = ["exerciseId": it.exercise.id, "sets": it.sets ?? 1, "restSec": it.restSec ?? 0]
            if it.isTime { d["durationSec"] = it.durationSec ?? 30 } else { d["reps"] = it.reps ?? 10 }
            return d
        }
        let body = try JSONSerialization.data(withJSONObject: ["cycles": card.cycles, "items": items])
        _ = try await call("PUT", "v1/workouts/\(id)/version", body: body)
    }
    /// «Вернуть оригинал»: удалить свою версию.
    func resetVersion(id: String) async throws { _ = try await call("DELETE", "v1/workouts/\(id)/version") }

    /// Сырой JSON входа плана: его же получат часы.
    func planData(id: String) async throws -> Data { try await call("GET", "v1/workouts/\(id)/plan") }

    func exercises() async throws -> [ExerciseRow] { try JSONDecoder().decode([ExerciseRow].self, from: try await call("GET", "v1/exercises")) }
    func workout(id: String) async throws -> WorkoutDetail { try JSONDecoder().decode(WorkoutDetail.self, from: try await call("GET", "v1/workouts/\(id)")) }
    func createWorkout(body: Data) async throws { _ = try await call("POST", "v1/workouts", body: body) }
    func updateWorkout(id: String, body: Data) async throws { _ = try await call("PUT", "v1/workouts/\(id)", body: body) }
    /// Личная копия любой доступной тренировки (чужую и системную править нельзя, копию — можно).
    func copyWorkout(id: String) async throws {
        let d = try await workout(id: id)
        let rows: [[String: Any]] = d.items.map { i in
            var r: [String: Any] = ["exerciseId": i.exerciseId, "phase": i.phase]
            if let v = i.sets { r["sets"] = v }; if let v = i.reps { r["reps"] = v }
            if let v = i.durationSec { r["durationSec"] = v }; if let v = i.restSec { r["restSec"] = v }
            return r
        }
        let body = try JSONSerialization.data(withJSONObject: ["name": d.name + tr(" (копия)"), "cycles": d.cycles, "cycleRestSec": d.cycleRestSec,
                                                                "restBetweenExerciseSec": d.restBetweenExerciseSec, "items": rows])
        try await createWorkout(body: body)
    }
    func deleteWorkout(id: String) async throws { _ = try await call("DELETE", "v1/workouts/\(id)") }

    func submit(_ body: Data) async throws { _ = try await call("POST", "v1/sync/sessions", body: body) }
}

/// Тело POST /v1/sync/sessions: итог из движка + журнал событий.
enum SubmitBody {
    static func make(session: Session, state: WorkoutState, workoutId: String?, weights: [Double] = [], phaseNames: (warmup: String, cooldown: String) = ("", "")) -> Data? {
        let events = session.events
        guard let w = session.currentWorkout,
              let start = events.first(where: { $0.kind == .started })?.at,
              let end = events.first(where: { $0.kind == .finished })?.at else { return nil }
        func name(_ k: EventKind) -> String {
            switch k {
            case .started: "started"; case .paused: "paused"; case .resumed: "resumed"; case .stepCompleted: "stepCompleted"; case .phaseSkipped: "phaseSkipped"; case .timeAdjusted: "timeAdjusted"
            case .stepBack: "stepBack"; case .resultEdited: "resultEdited"; case .resultRemoved: "resultRemoved"; case .plannedRepsSet: "plannedRepsSet"
            case .finished: "finished"; case .discarded: "discarded"; case .summaryDismissed: "summaryDismissed"
            }
        }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Упражнения: только основные, подходы одного упражнения — в одну строку.
        var order: [String] = [], reps: [String: [Int]] = [:], names: [String: String] = [:], kg: [String: [Double]] = [:]
        for (n, r) in state.results.enumerated() where r.phase == .main {
            if reps[r.id] == nil { order.append(r.id); names[r.id] = r.name }
            reps[r.id, default: []].append(r.reps)
            kg[r.id, default: []].append(n < weights.count ? weights[n] : 0)
        }
        let exercises: [[String: Any]] = order.map { id in
            var d: [String: Any] = ["name": names[id] ?? "", "sets": reps[id]?.count ?? 0, "reps": reps[id] ?? []]
            if let w = kg[id], w.contains(where: { $0 > 0 }) { d["weights"] = w }
            if let ex = session.plan.first(where: { $0.id == id })?.exerciseId, UUID(uuidString: ex) != nil { d["exerciseId"] = ex }
            return d
        }
        var body: [String: Any] = [
            "clientKey": w.uuidString, "status": "finished", "startedAt": iso.string(from: start), "finishedAt": iso.string(from: end),
            "durationSec": Int(state.summary.duration), "planVersion": 1, "deviceOrigin": "phone", "exercises": exercises,
            "events": events.map { ["id": $0.id.uuidString, "seq": $0.seq, "type": name($0.kind), "at": iso.string(from: $0.at)] },
        ]
        if let workoutId, UUID(uuidString: workoutId) != nil { body["workoutId"] = workoutId }
        // Разминка и заминка — одна отметка с названием набора, а не список упражнений.
        let warmDone = state.results.contains { $0.phase == .warmup }, coolDone = state.results.contains { $0.phase == .cooldown }
        body["warmup"] = ["done": warmDone, "name": warmDone ? phaseNames.warmup : ""] as [String: Any]
        body["cooldown"] = ["done": coolDone, "name": coolDone ? phaseNames.cooldown : ""] as [String: Any]
        // Пульс и калории — только если часы их измерили (ноль — измерения нет, не выдумываем).
        if let v = session.vitals {
            if v.kcal > 0 { body["kcal"] = v.kcal }
            if v.hrAvg >= 30, v.hrMax >= 30, v.hrMin >= 30 { body["hrAvg"] = v.hrAvg; body["hrMax"] = v.hrMax; body["hrMin"] = v.hrMin }
        }
        return try? JSONSerialization.data(withJSONObject: body)
    }
}
