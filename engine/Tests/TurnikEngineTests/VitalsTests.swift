import Testing
import Foundation
@testable import TurnikEngine

private func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("v-\(UUID()).jsonl") }
private let plan = [PlanStep(id: "a", name: "a", type: .time, duration: 600, phase: .main)]

@Suite("Пульс и калории с часов")
struct VitalsTests {
    @Test("показатели текущей тренировки сохраняются и отдаются")
    func stored() throws {
        let s = Session(plan: plan, journal: try Journal(url: tmp()))
        try s.perform(.started)
        let w = try #require(s.currentWorkout)
        try s.receive(.vitals(Vitals(workout: w, heartRate: 142, hrAvg: 128, hrMax: 171, hrMin: 82, kcal: 96)))
        #expect(s.vitals?.heartRate == 142)
        #expect(s.vitals?.kcal == 96)
    }

    @Test("показатели чужой тренировки игнорируются")
    func otherWorkout() throws {
        let s = Session(plan: plan, journal: try Journal(url: tmp()))
        try s.perform(.started)
        try s.receive(.vitals(Vitals(workout: UUID(), heartRate: 150, hrAvg: 1, hrMax: 1, hrMin: 1, kcal: 5)))
        #expect(s.vitals == nil)
    }

    @Test("новая тренировка начинается без старых показателей")
    func resetOnNewWorkout() throws {
        let s = Session(plan: plan, journal: try Journal(url: tmp()))
        try s.perform(.started)
        let w = try #require(s.currentWorkout)
        try s.receive(.vitals(Vitals(workout: w, heartRate: 140, hrAvg: 130, hrMax: 160, hrMin: 90, kcal: 50)))
        try s.perform(.finished); try s.perform(.summaryDismissed)
        try s.perform(.started)
        #expect(s.vitals == nil)
    }

    @Test("калории только растут: запоздавший старый пакет не откатывает число назад")
    func kcalMonotonic() throws {
        let s = Session(plan: plan, journal: try Journal(url: tmp()))
        try s.perform(.started)
        let w = try #require(s.currentWorkout)
        try s.receive(.vitals(Vitals(workout: w, heartRate: 140, hrAvg: 130, hrMax: 160, hrMin: 90, kcal: 80)))
        try s.receive(.vitals(Vitals(workout: w, heartRate: 120, hrAvg: 129, hrMax: 160, hrMin: 90, kcal: 60)))
        #expect(s.vitals?.kcal == 80)
        #expect(s.vitals?.heartRate == 120)   // текущий пульс — последний пришедший
    }
}
