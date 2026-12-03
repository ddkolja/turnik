import Testing
import Foundation
@testable import TurnikEngine

/// Планы, выданные настоящим Go-сервером на копии прода (GET /v1/workouts/{id}/plan), собираются движком.
@Suite("Планы с сервера")
struct ServerPlanTests {
    static func load(_ url: URL) throws -> PlanInput { try JSONDecoder().decode(PlanInput.self, from: Data(contentsOf: url)) }
    static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    static func isSkin(_ s: PlanStep) -> Bool { s.name.lowercased().contains("скин") || s.name.lowercased().contains("skin the cat") }

    @Test("Skin the Cat в основной части остаётся обычным шагом (правило 10 с — только для разминки)")
    func skinTheCatInMainIsUntouched() throws {
        let steps = buildPlan(try Self.load(Self.dir.appendingPathComponent("server-skin-the-cat.json")))
        let skin = steps.filter(Self.isSkin)
        #expect(!skin.isEmpty)
        #expect(skin.allSatisfy { $0.phase == .main && $0.duration != skinTheCatSeconds })
    }

    @Test("тот же план, где Skin the Cat поставлен в разминку: один шаг по времени 10 с")
    func skinTheCatInWarmup() throws {
        var input = try Self.load(Self.dir.appendingPathComponent("server-skin-the-cat.json"))
        let moved = input.main.filter { $0.exercise.nameEn == "Skin the Cat" }
        input.main.removeAll { $0.exercise.nameEn == "Skin the Cat" }
        input.warmupItems = moved
        let skin = buildPlan(input).filter(Self.isSkin)
        #expect(!skin.isEmpty)
        #expect(skin.allSatisfy { $0.phase == .warmup && $0.type == .time && $0.duration == skinTheCatSeconds })
    }

    @Test("обычный план собирается: есть основная часть")
    func plain() throws {
        let steps = buildPlan(try Self.load(Self.dir.appendingPathComponent("server-plain.json")))
        #expect(steps.contains { $0.phase == .main })
    }

    @Test("все планы каталога из TURNIK_PLANS_DIR собираются без ошибок (если каталог задан)")
    func wholeCatalog() throws {
        guard let path = ProcessInfo.processInfo.environment["TURNIK_PLANS_DIR"] else { return }
        let files = try FileManager.default.contentsOfDirectory(atPath: path).filter { $0.hasSuffix(".json") }
        #expect(files.count > 100)
        for f in files {
            let input = try Self.load(URL(fileURLWithPath: path).appendingPathComponent(f))
            let steps = buildPlan(input)
            #expect(!steps.isEmpty, "пустой план: \(f)")
            #expect(steps.contains { $0.phase == .main }, "нет основной части: \(f)")
        }
    }
}
