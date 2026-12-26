import Foundation

/// Очередь отправки результатов на диске: результат ложится в файл сразу, как только тренировка закончена,
/// и уходит на сервер, когда есть связь. Закрытие приложения, другая тренировка и обрыв сети его не теряют.
/// Повтор безопасен: сервер идемпотентен по `clientKey`.
enum Outbox {
    private static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("outbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func file(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).json") }

    static func put(_ id: UUID, _ body: Data, replace: Bool = false) {
        let f = file(id)
        if replace || !FileManager.default.fileExists(atPath: f.path) { try? body.write(to: f, options: .atomic) }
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
        guard let body = try? Data(contentsOf: file(id)) else { return .sent }
        do {
            try await Net.submit(body)
            try? FileManager.default.removeItem(at: file(id))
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
