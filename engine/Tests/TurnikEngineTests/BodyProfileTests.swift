import Testing
import Foundation
@testable import TurnikEngine

private let now = Date(timeIntervalSince1970: 1_796_600_000)   // декабрь 2026
private let step = PlanStep(id: "a", name: "Подтягивания", type: .reps, phase: .main)

@Suite("Калории по данным тела из профиля")
struct BodyProfileTests {
    @Test("возраст считается по дате рождения, пол берётся из профиля")
    func fromProfile() {
        let b = BodyProfile(kg: 95, birthDate: "1980-05-01", age: nil, gender: "FEMALE", now: now)
        #expect(b.age == 46)
        #expect(b.female)
        #expect(b.kg == 95)
    }

    @Test("расход растёт с весом тела, а не считается всегда на 70 кг")
    func weightMatters() {
        let light = BodyProfile(kg: 70), heavy = BodyProfile(kg: 105)
        let a = light.kcalPerSecond(heartRate: 0, step: step, resting: false, extraKg: 0)
        let b = heavy.kcalPerSecond(heartRate: 0, step: step, resting: false, extraKg: 0)
        #expect(abs(b / a - 1.5) < 0.001)
    }

    @Test("с пульсом считается по Keytel с возрастом и полом")
    func heartRate() {
        let b = BodyProfile(kg: 95, birthDate: nil, age: 46, gender: "MALE", now: now)
        let got = b.kcalPerSecond(heartRate: 140, step: step, resting: false, extraKg: 0)
        #expect(abs(got - Calories.kcalPerSecondHr(hr: 140, bodyKg: 95, age: 46, female: false)) < 1e-9)
    }
}
