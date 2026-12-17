import Testing
import Foundation
@testable import TurnikEngine

@Suite("Калории за повтор")
struct CaloriesRepTests {
    @Test("отжимания: КПД 0.22 без дополнительного множителя")
    func pushupsNoExtraMultiplier() throws {
        // 80 кг × 0.65 доля × 9.81 × 0.45 амплитуда / 0.22 КПД, Дж → ккал
        let expected = ((80.0 * 0.65) * 9.81 * 0.45 / 0.22) / 4184
        let got = try #require(Calories.kcalPerRep(name: "Отжимания", muscle: "CHEST", bodyKg: 80, extraKg: 0))
        #expect(abs(got - expected) < 1e-9)
    }
}
