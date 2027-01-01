import Foundation
import Security

/// Токен входа в Keychain (не в UserDefaults). На телефоне при смене уходит и на часы.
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
            if newValue == nil { OfflineStore.clear(); Task { @MainActor in PaceStore.clear() }; UserDefaults.standard.removeObject(forKey: "offline.prefetched") }
            if let v = newValue, let d = v.data(using: .utf8) {
                var add = q; add[kSecValueData as String] = d
                SecItemAdd(add as CFDictionary, nil)
            }
            Link.pushLang()   // язык, токен и адрес сервера идут на часы одним контекстом
        }
    }

    /// Чья учётка: номер человека из токена (без проверки подписи — только чтобы не показать чужое на этом устройстве).
    static var account: String? {
        guard let part = token?.split(separator: ".").dropFirst().first else { return nil }
        var b = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        guard let d = Data(base64Encoded: b), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return j["userId"] as? String
    }
}

/// Минимальный клиент для часов (и общий путь отправки результата): список и поиск, карточка, план, результат.
enum Net {
    static let prod = "https://turnik.dieza.net"
    /// Адрес сервера: пришёл с телефона, иначе из Info.plist, иначе боевой.
    static var base: URL {
        let s = UserDefaults.standard.string(forKey: "net.base") ?? (Bundle.main.object(forInfoDictionaryKey: "TurnikServerURL") as? String) ?? prod
        return URL(string: s) ?? URL(string: prod)!
    }
    static var signedIn: Bool { TokenStore.token != nil }

    struct Failure: LocalizedError { let status: Int; var errorDescription: String? { status == 401 ? tr("нужно войти на телефоне") : "\(tr("ошибка сервера")) \(status)" } }

    static func call(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        var r = URLRequest(url: URL(string: path, relativeTo: base)!.absoluteURL); r.httpMethod = method; r.httpBody = body
        r.timeoutInterval = 15
        if body != nil { r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let t = TokenStore.token { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        r.setValue(AppLang.code, forHTTPHeaderField: "X-Locale")
        let (d, code) = try await OfflineStore.data(for: r, path: path)
        guard (200..<300).contains(code) else { throw Failure(status: code) }
        return d
    }

    static func submit(_ body: Data) async throws { _ = try await call("POST", "v1/sync/sessions", body: body); await MainActor.run { NotificationCenter.default.post(name: Notification.Name("turnik.historyChanged"), object: nil) } }

    struct Workout: Decodable, Identifiable, Hashable {
        let id: String
        var nameRu: String
        var nameEn: String = ""
        var difficulty: Int = 0
        var durationMinutes: Int = 0
        var own: Bool = false
        var favorite: Bool = false
        var workoutType: String = ""
        var mainCount: Int = 0
        var descriptionRu: String = ""
        var imageUrl: String = ""
    }
    static func workouts(query: String, favorites: Bool = false, mine: Bool = false) async throws -> [Workout] {
        var parts: [String] = []
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty, let e = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { parts.append("q=\(e)") }
        if favorites { parts.append("fav=1") }
        if mine { parts.append("mine=1") }
        let path = "v1/workouts/search" + (parts.isEmpty ? "" : "?" + parts.joined(separator: "&"))
        return try JSONDecoder().decode([Workout].self, from: try await call("GET", path))
    }
    /// Сердечко на карточке: тот же список избранного, что на телефоне и на сайте.
    static func toggleFavorite(workoutId: String) async throws -> Bool {
        struct Reply: Decodable { let favorited: Bool }
        let body = try JSONSerialization.data(withJSONObject: ["id": workoutId])
        return try JSONDecoder().decode(Reply.self, from: try await call("POST", "v1/favorites/workouts", body: body)).favorited
    }
    static func card(id: String) async throws -> Data { try await call("GET", "v1/workouts/\(id)/card") }
    static func startPlan(id: String, warmup: String, cooldown: String) async throws -> Data {
        try await OfflineStore.startPlan(workout: id, warmup: warmup, cooldown: cooldown) {
            try await call("GET", "v1/workouts/\(id)/start?warmup=\(warmup)&cooldown=\(cooldown)")
        }
    }
}
