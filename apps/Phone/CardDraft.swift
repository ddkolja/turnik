import Foundation

/// Правки карточки, которые ещё не дошли до сервера. Каждая правка сразу ложится на диск и уходит на сервер;
/// без сети ждёт и отправляется, когда связь вернётся. Закрытие окна и приложения её не теряет.
struct CardDraft: Codable, Equatable {
    struct Phase: Codable, Equatable { var include: Bool; var selected: String? }
    var cycles: Int?
    var main: [CardItem]?
    var cycleRestSec: Int?
    var format: String?
    var toMax: Bool?
    var warmup: Phase?
    var cooldown: Phase?

    var isEmpty: Bool { self == CardDraft() }

    /// Тело PUT /v1/workouts/{id}/version: только то, что человек менял.
    var body: Data? {
        var f: [String: Any] = [:]
        if let main {
            f["cycles"] = cycles ?? 1
            f["items"] = main.map { it in
                var d: [String: Any] = ["exerciseId": it.exercise.id, "sets": it.sets ?? 1, "restSec": it.restSec ?? 0]
                if it.isTime { d["durationSec"] = it.durationSec ?? 30 } else if let r = it.reps { d["reps"] = r }
                if let v = it.weightKg { d["weightKg"] = v }
                if let v = it.amrap { d["amrap"] = v }
                if let v = it.roundNo { d["roundNo"] = v }
                if let v = it.targetReps { d["targetReps"] = v }
                return d
            }
        }
        if let cycleRestSec { f["cycleRestSec"] = cycleRestSec }
        if let format { f["format"] = format }
        if let toMax { f["toMax"] = toMax }
        for (k, p) in [("warmup", warmup), ("cooldown", cooldown)] {
            guard let p else { continue }
            var d: [String: Any] = ["include": true]
            if let s = p.selected { d["routineId"] = s }
            f[k] = d
        }
        return try? JSONSerialization.data(withJSONObject: f)
    }

    func apply(to c: inout CardData) {
        if let main { c.main = main; c.cycles = cycles ?? c.cycles }
        if let cycleRestSec { c.cycleRestSec = cycleRestSec }
        if let format { c.format = format }
        if let toMax { c.toMax = toMax }
        if let w = warmup { c.warmup.selected = w.selected ?? c.warmup.selected }
        if let w = cooldown { c.cooldown.selected = w.selected ?? c.cooldown.selected }
        c.hasVersion = true
    }
}

@MainActor
enum CardDrafts {
    enum Outcome { case saved, waiting, rejected(String) }

    private static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("card-drafts", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func file(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }

    static func read(_ id: String) -> CardDraft? { (try? Data(contentsOf: file(id))).flatMap { try? JSONDecoder().decode(CardDraft.self, from: $0) } }
    static func write(_ id: String, _ d: CardDraft) { try? JSONEncoder().encode(d).write(to: file(id), options: .atomic) }
    static func drop(_ id: String) { try? FileManager.default.removeItem(at: file(id)) }

    private static var sending: [String: Task<Outcome, Never>] = [:]

    /// Отправить правки этой тренировки. Одновременно идёт одна отправка: иначе ранняя могла бы прийти последней.
    @discardableResult static func send(_ id: String) async -> Outcome {
        while let t = sending[id] { _ = await t.value }
        guard let d = read(id), let body = d.body else { return .saved }
        let t = Task { () -> Outcome in
            do {
                _ = try await API.shared.send("PUT", "v1/workouts/\(id)/version", body: body)
                if read(id) == d { drop(id) }   // пока отправлялось, могли поправить ещё
                return .saved
            } catch is URLError { return .waiting }
            catch {
                if Connection.shared.offline { return .waiting }
                return .rejected(errorText(error))
            }
        }
        sending[id] = t
        let r = await t.value
        sending[id] = nil
        return r
    }

    /// Личная копия тренировки такой, какой человек её видит: с его правками, видом, объёмами, разминкой и заминкой.
    static func copy(_ id: String, card: CardData? = nil) async throws -> String {
        let c: CardData
        if let card { c = card } else { c = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: id)) }
        let new = try await API.shared.copyWorkout(id: id, card: c)
        write(new, CardDraft(cycles: c.cycles, main: c.main, cycleRestSec: c.cycleRestSec, format: c.shape, toMax: c.isMax,
                             warmup: .init(include: true, selected: c.warmup.selected),
                             cooldown: .init(include: true, selected: c.cooldown.selected)))
        _ = await send(new)
        return new
    }

    /// Связь вернулась или приложение открыли: отправить всё, что ждёт.
    static func flush() async {
        guard TokenStore.token != nil else { return }
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where f.hasSuffix(".json") {
            if case .waiting = await send(String(f.dropLast(5))) { return }
        }
    }
}
