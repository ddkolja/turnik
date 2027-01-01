import Foundation

/// Очередь отправки результатов на диске: результат ложится в файл сразу, как только тренировка закончена,
/// и уходит на сервер, когда есть связь. Закрытие приложения, другая тренировка и обрыв сети его не теряют.
/// Повтор безопасен: сервер идемпотентен по `clientKey`.
enum Outbox {
    /// Корень очереди. В тестах подменяется на временный каталог.
    nonisolated(unsafe) static var base: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    /// Учётка, чью очередь видим. В тестах подменяется; в приложении — из токена.
    nonisolated(unsafe) static var accountOverride: String?

    /// Очередь каждой учётки лежит в своём каталоге: записи одного человека не уходят с токеном другого (STABILIZATION 2.2).
    /// Без учётки (вышли) — отдельный каталог: ничего не отправляется, пока не войдёт владелец.
    private static var dir: URL {
        migrateOnce(root)
        let raw = accountOverride ?? TokenStore.account ?? ""
        let safe = raw.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let d = root.appendingPathComponent(safe.isEmpty ? "_none" : safe, isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static var root: URL { base.appendingPathComponent("outbox", isDirectory: true) }

    nonisolated(unsafe) private static var migratedRoots = Set<String>()
    /// Записи до разделения по учёткам не знают владельца: переносим файлы, лежавшие прямо в корне, в `legacy`. Не отправляем.
    private static func migrateOnce(_ root: URL) {
        guard migratedRoots.insert(root.path).inserted else { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: root.path) else { return }
        let legacy = root.appendingPathComponent("legacy", isDirectory: true)
        for name in items where name.hasSuffix(".json") {
            try? fm.createDirectory(at: legacy, withIntermediateDirectories: true)
            try? fm.moveItem(at: root.appendingPathComponent(name), to: legacy.appendingPathComponent(name))
        }
    }
    private static func file(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).json") }

    /// Нет `true` — запись на диск не удалась: тренировку надо сохранить снова, а не считать сохранённой.
    @discardableResult
    static func put(_ id: UUID, _ body: Data, replace: Bool = false) -> Bool {
        let f = file(id)
        guard replace || !FileManager.default.fileExists(atPath: f.path) else { return true }
        do { try body.write(to: f, options: .atomic); return true } catch { return false }
    }
    static var pending: [UUID] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).compactMap { $0.hasSuffix(".json") ? UUID(uuidString: String($0.dropLast(5))) : nil }
    }
    private static var failedDir: URL { dir.appendingPathComponent("failed", isDirectory: true) }
    /// Сервер отказал: сами не уходят, но человек может посмотреть, отправить ещё раз или удалить.
    static var rejected: [UUID] {
        ((try? FileManager.default.contentsOfDirectory(atPath: failedDir.path)) ?? []).compactMap { $0.hasSuffix(".json") ? UUID(uuidString: String($0.dropLast(5))) : nil }
    }
    static var unsentCount: Int { Set(pending + rejected).count }
    static func body(_ id: UUID) -> Data? { (try? Data(contentsOf: file(id))) ?? (try? Data(contentsOf: failedDir.appendingPathComponent("\(id.uuidString).json"))) }
    /// Вернуть отвергнутую в очередь.
    static func requeue(_ id: UUID) {
        let f = failedDir.appendingPathComponent("\(id.uuidString).json")
        if FileManager.default.fileExists(atPath: file(id).path) { try? FileManager.default.removeItem(at: f) } else { try? FileManager.default.moveItem(at: f, to: file(id)) }
    }
    /// После ответа сервера удаляем только ту версию, что отправили. Если за время запроса записали новую ревизию, она остаётся.
    static func removeIfUnchanged(_ id: UUID, sent: Data) {
        guard let now = try? Data(contentsOf: file(id)), now == sent else { return }
        try? FileManager.default.removeItem(at: file(id))
    }
    static func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(id))
        try? FileManager.default.removeItem(at: failedDir.appendingPathComponent("\(id.uuidString).json"))
    }
    /// Какая по счёту запись этой тренировки ждёт отправки (0 — первая, без продолжений).
    static func revision(_ id: UUID) -> Int {
        (try? Data(contentsOf: file(id))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.flatMap { $0["revision"] as? Int } ?? 0
    }
    static func isPending(_ id: UUID) -> Bool { FileManager.default.fileExists(atPath: file(id).path) }
    /// Сервер отказался принимать: сама эта запись уже не уйдёт.
    static func isRejected(_ id: UUID) -> Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent("failed/\(id.uuidString).json").path) }

    enum Outcome { case sent, retryLater(String), rejected(Int) }

    /// Отправить одну запись. Ответ 4xx (кроме 401, 408, 429) — запись «битая», сервер её не примет никогда: уходит в `failed`.
    static func send(_ id: UUID) async -> Outcome {
        let body: Data
        do {
            body = try Data(contentsOf: file(id))
        } catch {
            // Файла нет — отправлять нечего. Ошибка чтения — запись на месте, но не прочитана: отправки не было, повторим позже.
            guard FileManager.default.fileExists(atPath: file(id).path) else { return .sent }
            return .retryLater(error.localizedDescription)
        }
        do {
            try await Net.submit(body)
            removeIfUnchanged(id, sent: body)
            return .sent
        } catch let e as Net.Failure where (400..<500).contains(e.status) && ![401, 408, 429].contains(e.status) {
            let bad = dir.appendingPathComponent("failed", isDirectory: true)
            try? FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: bad.appendingPathComponent("\(id.uuidString).json"))
            try? FileManager.default.moveItem(at: file(id), to: bad.appendingPathComponent("\(id.uuidString).json"))
            return .rejected(e.status)
        } catch {
            return .retryLater(error.localizedDescription)
        }
    }
}
