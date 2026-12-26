import SwiftUI
import HealthKit

/// Только для проверок в симуляторе: пишет в «Здоровье» поездку на 30 км, как это сделали бы часы или Strava.
@main struct RideWriter: App {
    @State private var text = "…"
    var body: some Scene {
        WindowGroup {
            Text(text).accessibilityIdentifier("ride-state").task {
                let store = HKHealthStore(), distance = HKQuantityType(.distanceCycling), energy = HKQuantityType(.activeEnergyBurned), heart = HKQuantityType(.heartRate)
                do {
                    try await store.requestAuthorization(toShare: [.workoutType(), distance, energy, heart], read: [])
                    let end = Date().addingTimeInterval(-300), start = end.addingTimeInterval(-5400)
                    let c = HKWorkoutConfiguration(); c.activityType = .cycling; c.locationType = .outdoor
                    let b = HKWorkoutBuilder(healthStore: store, configuration: c, device: nil)
                    try await b.beginCollection(at: start)
                    let bpm = HKUnit.count().unitDivided(by: .minute())
                    try await b.addSamples([
                        HKQuantitySample(type: distance, quantity: .init(unit: .meter(), doubleValue: 30_000), start: start, end: end),
                        HKQuantitySample(type: energy, quantity: .init(unit: .kilocalorie(), doubleValue: 640), start: start, end: end),
                        HKQuantitySample(type: heart, quantity: .init(unit: bpm, doubleValue: 130), start: start, end: start.addingTimeInterval(5)),
                        HKQuantitySample(type: heart, quantity: .init(unit: bpm, doubleValue: 150), start: end.addingTimeInterval(-5), end: end),
                    ])
                    try await b.endCollection(at: end)
                    _ = try await b.finishWorkout()
                    text = "записано"
                } catch { text = "ошибка: \(error.localizedDescription)" }
            }
        }
    }
}
