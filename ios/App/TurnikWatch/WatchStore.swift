import Foundation

/// ЗАПАС НА САМИХ ЧАСАХ.
///
/// Приказ 24.11.2026: можно прийти на тренировку с одними часами, телефон оставить дома,
/// и всё должно работать. И без интернета тоже.
///
/// До этого часы брали каталог и тренировку только с сервера, причём нарочно мимо всякого
/// запаса (`reloadIgnoringLocalAndRemoteCacheData`). Нет связи — нет каталога, нет занятия.
/// А законченная тренировка, которую не удалось отправить, просто пропадала.
///
/// Здесь: каталог и открытые тренировки лежат на часах, а неотправленные занятия ждут
/// своей очереди и уходят, когда связь появится.
enum WatchStore {
    private static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("turnik", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private static func file(_ name: String) -> URL {
        // Косые в номерах тренировок превратили бы имя файла в путь
        dir.appendingPathComponent(name.replacingOccurrences(of: "/", with: "_") + ".json")
    }

    static func save(_ data: Data, as name: String) {
        try? data.write(to: file(name), options: .atomic)
    }

    static func load(_ name: String) -> Data? {
        try? Data(contentsOf: file(name))
    }

    // MARK: - Неотправленные тренировки
    //
    // Законченное занятие дороже всего: его нельзя потерять ни при каких обстоятельствах.
    // Не ушло — ложится сюда и уходит позже, когда связь вернётся.

    private static let queueName = "pending_sessions"

    static func queue(_ body: [String: Any]) {
        var all = pending()
        all.append(body)
        // Больше двадцати не копим: это уже не «связь пропала», а что-то другое
        if all.count > 20 { all.removeFirst(all.count - 20) }
        if let d = try? JSONSerialization.data(withJSONObject: all) { save(d, as: queueName) }
    }

    static func pending() -> [[String: Any]] {
        guard let d = load(queueName),
              let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return [] }
        return a
    }

    static func setPending(_ all: [[String: Any]]) {
        if all.isEmpty { try? FileManager.default.removeItem(at: file(queueName)); return }
        if let d = try? JSONSerialization.data(withJSONObject: all) { save(d, as: queueName) }
    }
}
