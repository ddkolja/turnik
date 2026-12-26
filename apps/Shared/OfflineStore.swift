import Foundation
import CryptoKit
import TurnikEngine

/// Запас на устройстве, чтобы заниматься без сети: ответы сервера как есть, планы и наборы разминки/заминки.
/// Лежит в Application Support (система не чистит его сама), при выходе из учётки стирается.
enum OfflineStore {
    private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("offline", isDirectory: true)
    }
    private static func file(_ key: String) -> URL {
        let dir = root.appendingPathComponent(AppLang.code, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
    }
    static func read(_ key: String) -> Data? { try? Data(contentsOf: file(key)) }
    static func write(_ key: String, _ data: Data) { try? data.write(to: file(key), options: .atomic) }
    /// Сколько секунд назад записано; нет записи — nil.
    static func age(_ key: String) -> TimeInterval? {
        (try? FileManager.default.attributesOfItem(atPath: file(key).path)[.modificationDate] as? Date).map { Date().timeIntervalSince($0) }
    }
    static func clear() {
        try? FileManager.default.removeItem(at: root)
        UserDefaults.standard.removeObject(forKey: "health.workouts.sent")
        UserDefaults.standard.removeObject(forKey: "health.weight.sentAt")   // у другой учётки свой дневник веса
        // Неотправленные правки карточек — той же учётки.
        try? FileManager.default.removeItem(at: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("card-drafts", isDirectory: true))
    }

    /// Запрос с запасом: GET без сети (или при поломке сервера) отдаёт последний удачный ответ.
    static func data(for request: URLRequest, path: String) async throws -> (Data, Int) {
        let usable = request.httpMethod == "GET" && !path.hasPrefix("v1/auth/") && path != "v1/live"   // ход тренировки — только свежий
        let saved = usable ? read(path) : nil
        var r = request
        if saved != nil { r.timeoutInterval = 5 }   // есть чем ответить — долго не ждём
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            await Connection.shared.note(code)
            if code >= 500, let saved { return (saved, 200) }
            if usable, (200..<300).contains(code) { write(path, d) }
            return (d, code)
        } catch let e as URLError where e.code != .cancelled {
            await Connection.shared.note(nil)
            if let saved { return (saved, 200) }
            throw e
        }
    }

    // MARK: план для старта

    private static func setKey(_ phase: PlanStep.Phase, _ id: String) -> String { "set/\(phase.rawValue)/\(id)" }
    static func hasPlan(_ workout: String) -> Bool { read("base/\(workout)") != nil }

    /// Пришёл план с сервера: запомнить его и наборы. Заминку берём только из плана без разминки — иначе она урезана.
    static func remember(plan: Data, workout: String, warmup: String, cooldown: String) {
        write("base/\(workout)", plan)
        if warmup != "none", let s = offlineSet(plan: plan, phase: .warmup) { write(setKey(.warmup, warmup), s) }
        if warmup == "none", cooldown != "none", let s = offlineSet(plan: plan, phase: .cooldown) { write(setKey(.cooldown, cooldown), s) }
    }

    /// Разложить пачку с сервера по тем же местам, куда попадают одиночные ответы.
    static func keep(bundle: Data) {
        let b = offlineBundle(bundle)
        for w in b.workouts { write("v1/workouts/\(w.id)/card", w.card); write("base/\(w.id)", w.plan) }
        for s in b.sets { write(setKey(s.phase, s.id), s.data) }
    }

    /// Собрать план без сети. `card` — карточка с правками человека. nil — этой тренировки в запасе нет.
    static func plan(workout: String, warmup: String, cooldown: String, card: Data? = nil) -> Data? {
        guard let base = read("base/\(workout)") ?? read("v1/workouts/\(workout)/card") else { return nil }
        let w = warmup == "none" ? nil : read(setKey(.warmup, warmup))
        let c = cooldown == "none" ? nil : read(setKey(.cooldown, cooldown))
        if (warmup != "none" && w == nil) || (cooldown != "none" && c == nil) { return nil }
        return offlinePlan(base: base, warmup: w, cooldown: c, card: card)
    }

    struct NotSaved: LocalizedError { var errorDescription: String? { tr("Нет сети, а эта тренировка ещё не сохранена на телефоне.") } }

    /// План для старта: с сервера, а без него — из запаса.
    static func startPlan(workout: String, warmup: String, cooldown: String, card: Data? = nil, fetch: () async throws -> Data) async throws -> Data {
        do {
            let d = try await fetch()
            remember(plan: d, workout: workout, warmup: warmup, cooldown: cooldown)
            return d
        } catch let e as URLError where e.code != .cancelled {
            if let d = plan(workout: workout, warmup: warmup, cooldown: cooldown, card: card) { return d }
            throw NotSaved()
        }
    }
}
