import Testing
import Foundation
@testable import TurnikEngine

@Suite("План без сети: сборка из запаса")
struct OfflineTests {
    private func ex(_ id: String) -> String { "{\"id\":\"\(id)\",\"reps\":10,\"sets\":3,\"restSec\":60,\"exercise\":{\"id\":\"\(id)\",\"nameRu\":\"\(id)\",\"exerciseType\":\"REPS\",\"legacyId\":\"old-\(id)\"}}" }
    private func base() -> Data {
        Data("{\"workoutId\":\"w\",\"format\":\"CIRCUIT\",\"durationMinutes\":20,\"cycles\":3,\"cycleRestSec\":90,\"main\":[\(ex("pull")),\(ex("push"))],\"warmupItems\":[\(ex("hang"))],\"cooldownItems\":[],\"warmupName\":\"Старая\"}".utf8)
    }
    private func set(_ name: String, _ ids: [String]) -> Data { Data("{\"name\":\"\(name)\",\"items\":[\(ids.map(ex).joined(separator: ","))]}".utf8) }
    private func decode(_ d: Data?) throws -> PlanInput { try JSONDecoder().decode(PlanInput.self, from: try #require(d)) }
    private func names(_ d: Data?) throws -> [String: String] {
        let data = try #require(d)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let o = try #require(json)
        return ["w": o["warmupName"] as? String ?? "", "c": o["cooldownName"] as? String ?? ""]
    }

    @Test("есть связь — сервер ответил; нет ответа или сервер сломан — нет связи")
    func reachable() {
        let cases: [(Int?, Bool)] = [(200, true), (204, true), (401, true), (404, true), (422, true), (500, false), (502, false), (503, false), (nil, false)]
        for (status, expected) in cases { #expect(serverReachable(status: status) == expected, "статус \(String(describing: status))") }
    }

    @Test("без разминки и заминки: основная часть цела, прежние наборы убраны")
    func none() throws {
        let d = offlinePlan(base: base(), warmup: nil, cooldown: nil)
        let p = try decode(d)
        #expect(p.main.map(\.id) == ["pull", "push"] && p.cycles == 3 && p.warmupItems.isEmpty && p.cooldownItems.isEmpty)
        #expect(p.main[0].exercise.legacyId == "old-pull")
        #expect(try names(d) == ["w": "", "c": ""])
    }

    @Test("выбранные наборы подставляются; сделанное в разминке в заминке не повторяется")
    func sets() throws {
        let d = offlinePlan(base: base(), warmup: set("Разминка", ["hang", "swing"]), cooldown: set("Заминка", ["hang", "stretch"]))
        let p = try decode(d)
        #expect(p.warmupItems.map(\.id) == ["hang", "swing"])
        #expect(p.cooldownItems.map(\.id) == ["stretch"])
        #expect(try names(d) == ["w": "Разминка", "c": "Заминка"])
    }

    @Test("правки на карточке действуют и без сети: порядок, числа, круги, добавленное упражнение")
    func edits() throws {
        let card = Data("{\"cycles\":5,\"main\":[{\"id\":\"push\",\"sets\":4,\"reps\":8,\"restSec\":30,\"exercise\":{\"id\":\"push\",\"nameRu\":\"push\",\"exerciseType\":\"REPS\"}},{\"id\":\"new\",\"sets\":2,\"reps\":5,\"restSec\":10,\"exercise\":{\"id\":\"new\",\"nameRu\":\"Новое\",\"exerciseType\":\"REPS\"}}]}".utf8)
        let p = try decode(offlinePlan(base: base(), warmup: nil, cooldown: nil, card: card))
        #expect(p.cycles == 5 && p.main.map(\.id) == ["push", "new"])
        #expect(p.main[0].sets == 4 && p.main[0].reps == 8 && p.main[0].restSec == 30)
        #expect(p.main[0].exercise.legacyId == "old-push")   // описание берётся полное, из плана
        #expect(p.main[1].exercise.nameRu == "Новое")
    }

    @Test("пачка с сервера раскладывается на карточки, планы и наборы; из них собирается план")
    func bundle() throws {
        let plan = String(decoding: base(), as: UTF8.self)
        let json = "{\"workouts\":[{\"card\":{\"workoutId\":\"w\",\"cycles\":3},\"plan\":\(plan)},{\"card\":{}}],\"sets\":[{\"id\":\"s1\",\"type\":\"WARMUP\",\"name\":\"Разминка\",\"items\":[\(ex("swing"))]},{\"id\":\"s2\",\"type\":\"COOLDOWN\",\"name\":\"Заминка\",\"items\":[\(ex("stretch"))]},{\"id\":\"s3\",\"type\":\"WARMUP\",\"name\":\"Пустая\",\"items\":[]}]}"
        let b = offlineBundle(Data(json.utf8))
        #expect(b.workouts.map(\.id) == ["w"] && b.sets.map(\.id) == ["s1", "s2"] && b.sets.map(\.phase) == [.warmup, .cooldown])
        let d = offlinePlan(base: b.workouts[0].plan, warmup: b.sets[0].data, cooldown: b.sets[1].data)
        let p = try decode(d)
        #expect(p.main.count == 2 && p.warmupItems.map(\.id) == ["swing"] && p.cooldownItems.map(\.id) == ["stretch"])
        #expect(p.warmupItems[0].exercise.legacyId == "old-swing")
        #expect(try names(d) == ["w": "Разминка", "c": "Заминка"])
        #expect(offlineBundle(Data("мусор".utf8)).workouts.isEmpty)
    }

    @Test("набор из ответа сервера запоминается вместе с названием; пустой — нет")
    func extract() throws {
        let s = try #require(offlineSet(plan: base(), phase: .warmup))
        let p = try decode(offlinePlan(base: base(), warmup: s, cooldown: nil))
        #expect(p.warmupItems.map(\.id) == ["hang"])
        #expect(offlineSet(plan: base(), phase: .cooldown) == nil)
    }
}
