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

    @Test("пульс на экране не пропадает: последний замер показывается, пока он есть")
    func shownPulseStays() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func v(_ age: TimeInterval) -> Vitals { Vitals(workout: UUID(), heartRate: 140, hrAvg: 130, hrMax: 160, hrMin: 90, kcal: 1, at: now.addingTimeInterval(-age)) }
        #expect(v(0).shownPulse == 140)
        #expect(v(10).shownPulse == 140)
        #expect(v(300).shownPulse == 140)   // пачка после сна экрана — значение остаётся
        #expect(Vitals(workout: UUID(), heartRate: 140, hrAvg: 0, hrMax: 0, hrMin: 0, kcal: 0).shownPulse == 0)   // замера не было — 0
    }

    @Test("расчёт калорий не теряет пульс из-за короткой паузы между замерами")
    func energySurvivesShortGap() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func v(_ age: TimeInterval) -> Vitals { Vitals(workout: UUID(), heartRate: 140, hrAvg: 130, hrMax: 160, hrMin: 90, kcal: 1, at: now.addingTimeInterval(-age)) }
        #expect(v(10).energyPulse(at: now) == 140)
        #expect(v(59).energyPulse(at: now) == 140)
        #expect(v(60).energyPulse(at: now) == 130)   // пропуск заполняется средним (владелец, 25.12.2026)
        #expect(v(599).energyPulse(at: now) == 130)
        #expect(v(600).energyPulse(at: now) == 0)   // датчика давно нет — считаем по упражнению
    }

    @Test("запоздавший старый замер не заменяет новый")
    func olderSampleIgnored() throws {
        let s = Session(plan: plan, journal: try Journal(url: tmp()))
        try s.perform(.started)
        let w = try #require(s.currentWorkout)
        let now = Date()
        try s.receive(.vitals(Vitals(workout: w, heartRate: 150, hrAvg: 130, hrMax: 150, hrMin: 90, kcal: 10, at: now)))
        try s.receive(.vitals(Vitals(workout: w, heartRate: 95, hrAvg: 120, hrMax: 150, hrMin: 90, kcal: 20, at: now.addingTimeInterval(-40))))
        #expect(s.vitals?.heartRate == 150 && s.vitals?.at == now)
        #expect(s.vitals?.kcal == 20)
    }
}

@Suite("Фактическое время подхода")
struct SetTimeTests {
    @Test("идёт с начала подхода, пауза не считается; в результат пишется то же")
    func pauseExcluded() throws {
        let s = Session(plan: [PlanStep(id: "a", name: "a", type: .reps, reps: 10, phase: .main), PlanStep(id: "b", name: "b", type: .reps, reps: 5, phase: .main)], journal: try Journal(url: tmp()))
        nonisolated(unsafe) var t = Date(timeIntervalSince1970: 1_000_000)
        s.now = { t }
        try s.perform(.started)
        for _ in 0..<3 where s.state().phase == .intro { try s.perform(.phaseSkipped) }
        t += 20
        #expect(Int(s.state().phaseElapsed) == 20)
        try s.perform(.paused); t += 100
        #expect(Int(s.state().phaseElapsed) == 20)
        try s.perform(.resumed); t += 15
        #expect(Int(s.state().phaseElapsed) == 35)
        try s.perform(.stepCompleted(reps: 10))
        #expect(s.state().results.first?.seconds == 35)
    }
}

/// Замер переживает новый план и перезапуск: его сохраняют и отдают новому сеансу той же тренировки; чужой не принимается.
@Test func vitalsSurviveSessionRebuild() throws {
    let j = Journal.open(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).jsonl"))
    let first = Session(plan: [], journal: j)
    try first.perform(.started)
    let w = try #require(first.currentWorkout), at = Date(timeIntervalSince1970: 1_800_000_000)
    first.setVitals(Vitals(workout: w, heartRate: 131, hrAvg: 120, hrMax: 150, hrMin: 80, kcal: 40, at: at))
    let saved = try JSONEncoder().encode(try #require(first.vitals))
    let second = Session(plan: [], journal: j)
    #expect(second.vitals == nil)
    second.setVitals(try JSONDecoder().decode(Vitals.self, from: saved))
    #expect(second.vitals?.shownPulse == 131 && second.vitals?.at == at)
    try second.perform(.discarded); try second.perform(.started)
    second.setVitals(try JSONDecoder().decode(Vitals.self, from: saved))
    #expect(second.vitals == nil)
}
