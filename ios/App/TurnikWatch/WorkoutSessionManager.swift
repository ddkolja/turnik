import Foundation
import HealthKit

/// Сеанс тренировки HealthKit.
///
/// Зачем он нужен, кроме калорий: пока сеанс идёт, часы считают приложение
/// «тренировочным». Поднял руку — возвращается экран тренировки, а не циферблат.
/// Именно этого и не хватало: с брусьев не нужно ничего искать, часы сами
/// показывают, что идёт занятие. Плюс приложение не засыпает и держит датчики.
@MainActor
final class WorkoutSessionManager: NSObject, ObservableObject {
    static let shared = WorkoutSessionManager()

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    /// Активные калории от самих часов, а не расчёт по времени.
    @Published var calories: Int = 0
    @Published var heartRate: Int = 0
    @Published var running = false
    /// Замеры пульса за текущий сеанс: [мс от 1970, удары в минуту] — для графика на телефоне и в истории.
    /// НЕ @Published нарочно: этот массив никто не рисует, а пополняется он по нескольку раз
    /// в секунду. Пока он был наблюдаемым, каждый замер перерисовывал весь экран тренировки —
    /// часы клинило прямо во время подхода.
    var hrSamples: [[Double]] = []

    private override init() { super.init() }

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set = [HKQuantityType.workoutType()]
        let read: Set = [
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.heartRate),
            HKObjectType.activitySummaryType(),
        ]
        try? await store.requestAuthorization(toShare: share, read: read)
    }

    func start() {
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        hrSamples = []
        let cfg = HKWorkoutConfiguration()
        // Работа на турнике и брусьях — это функциональная силовая
        cfg.activityType = .functionalStrengthTraining
        cfg.locationType = .outdoor

        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = self
            b.delegate = self
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            session = s
            builder = b
            running = true
        } catch {
            NSLog("Workout session: \(error.localizedDescription)")
        }
    }

    func pause() { session?.pause() }
    func resume() { session?.resume() }

    /// save: false — тренировку вёл телефон, и в «Здоровье» её записывает он сам.
    /// Иначе там появлялся бы дубль.
    func end(save: Bool = true) {
        guard let s = session, let b = builder else { return }
        let now = Date()
        s.end()
        b.endCollection(withEnd: now) { _, _ in
            if save { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
        }
        session = nil
        builder = nil
        running = false
    }
}

extension WorkoutSessionManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState,
                                    from: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {}
}

extension WorkoutSessionManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        for t in types {
            guard let q = t as? HKQuantityType, let stat = b.statistics(for: q) else { continue }
            if q == HKQuantityType(.activeEnergyBurned) {
                let v = stat.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                Task { @MainActor in self.calories = Int(v.rounded()) }
            } else if q == HKQuantityType(.heartRate) {
                let unit = HKUnit.count().unitDivided(by: .minute())
                let v = stat.mostRecentQuantity()?.doubleValue(for: unit) ?? 0
                Task { @MainActor in
                    self.heartRate = Int(v.rounded())
                    guard v > 0 else { return }
                    self.hrSamples.append([Date().timeIntervalSince1970 * 1000, v.rounded()])
                    if self.hrSamples.count > 6000 { self.hrSamples.removeFirst(self.hrSamples.count - 6000) }
                }
            }
        }
    }
}
