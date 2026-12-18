import Foundation
import TurnikEngine

/// Темп человека по упражнениям на устройстве. Читается и пишется только локально, поэтому работает без сети;
/// на сервер уходит в фоне, когда связь есть (повтор безопасен: сервер просто заменяет значение).
/// Лежит в Application Support, не зависит от языка; при выходе из учётки стирается.
@MainActor
enum PaceStore {
    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("pace.json")
    }
    private static var cache: PaceBook?
    private static var lastTry = Date.distantPast
    private static var busy = false

    static var book: PaceBook {
        if let c = cache { return c }
        let b = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PaceBook.self, from: $0) } ?? PaceBook()
        cache = b
        return b
    }
    private static func save(_ b: PaceBook) {
        cache = b
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(b) { try? d.write(to: file, options: .atomic) }
    }
    static func clear() { cache = nil; lastTry = .distantPast; try? FileManager.default.removeItem(at: file) }

    /// Занятие что-то выучило: записать на устройство сразу.
    static func record(_ learned: [String: LearnedPace]) {
        var b = book
        let before = b
        b.record(learned)
        if b != before { save(b) }
    }

    /// Правила времени подхода для этого человека: профиль тела, уровень, частота занятий и выученный темп.
    static func options(into o: inout RunOptions) {
        let body = UserDefaults.standard.data(forKey: "body").flatMap { try? JSONDecoder().decode(BodyProfile.self, from: $0) } ?? BodyProfile()
        let n = UserDefaults.standard.object(forKey: "sessions8w") as? Int
        o.pace = body.paceProfile(sessionsLast8Weeks: n)
        book.apply(to: &o)
    }

    /// Отправить неотправленное и забрать с сервера остальное. Без сети и без входа — ничего не делает и не мешает.
    static func sync(force: Bool = false) {
        guard Net.signedIn, !busy, force || Date().timeIntervalSince(lastTry) > 60 else { return }
        lastTry = Date(); busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let sent = book.unsent
                if !sent.isEmpty {
                    let body = try JSONEncoder().encode(["pace": sent.mapValues { Wire(secPerRep: $0.secPerRep, samples: $0.samples) }])
                    _ = try await Net.call("PUT", "v1/me/pace", body: body)
                    var b = book; b.markSent(sent); save(b)
                }
                #if os(watchOS)
                try await pullProfile()   // часы главные: профиль берут сами, не ждут телефон
                #endif
                let d = try await Net.call("GET", "v1/me/pace")
                struct R: Decodable { let pace: [String: Wire] }
                var b = book
                b.merge(server: try JSONDecoder().decode(R.self, from: d).pace.mapValues { LearnedPace(secPerRep: $0.secPerRep, samples: $0.samples) })
                save(b)
            } catch {
                Diag.log("pace sync: \(error.localizedDescription)")
            }
        }
    }
    #if os(watchOS)
    /// Данные человека для времени подхода и калорий: уровень, рост, вес, возраст и число занятий за 8 недель — напрямую с сервера.
    private static func pullProfile() async throws {
        struct Me: Decodable {
            var birthDate: String?; var age: Int?; var gender: String?; var heightCm: Double?
            var currentWeightKg: Double?; var experienceLevel: String?; var workoutsLast8Weeks: Int?
        }
        let me = try JSONDecoder().decode(Me.self, from: try await Net.call("GET", "v1/me"))
        let b = BodyProfile(kg: me.currentWeightKg, birthDate: me.birthDate, age: me.age, gender: me.gender, heightCm: me.heightCm, experience: me.experienceLevel)
        UserDefaults.standard.set(try? JSONEncoder().encode(b), forKey: "body")
        if let n = me.workoutsLast8Weeks { UserDefaults.standard.set(n, forKey: "sessions8w") }
    }
    #endif
    private struct Wire: Codable { let secPerRep: Double; let samples: Int }
}
