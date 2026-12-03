import HealthKit
import TurnikEngine

/// Основной сеанс HealthKit на часах (WWDC23 10023): часы собирают пульс и калории, iPhone получает зеркало.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var saveOnEnd = false
    /// `end()` уже отправлен сеансу: повторный вызов до подтверждения `.ended` даёт ошибку «Unable to perform end from state Ended».
    private var ending = false
    var onChange: (@Sendable () -> Void)?

    override func start() {
        guard session == nil else { return }
        guard HKHealthStore.isHealthDataAvailable() else { real = tr("HealthKit недоступен"); return }
        let types: Set<HKSampleType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        store.requestAuthorization(toShare: [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)], read: types) { [weak self] ok, err in
            if !ok { self?.real = tf("доступ отклонён: %@", err?.localizedDescription ?? "-") }
            self?.begin()
        }
    }

    private func begin() {
        guard session == nil else { return }
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .traditionalStrengthTraining
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = self; b.delegate = self
            session = s; builder = b
            let t = Date()
            s.startActivity(with: t)
            real = tf("запуск auth=%@", store.authorizationStatus(for: HKObjectType.workoutType()).rawValue)
            b.beginCollection(withStart: t) { _, _ in }
            Task { try? await s.startMirroringToCompanionDevice() }
        } catch { real = tf("не создан: %@", error.localizedDescription) }
    }

    override func end(save: Bool) {
        saveOnEnd = save
        closedWorkout = current()
        guard let s = session else { alive = false; lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи"); return }
        alive = false
        lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи")
        guard !ending, s.state == .running || s.state == .paused else { return }
        ending = true
        s.end()
    }

    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = (real.hasPrefix(tr("запуск")) || real.contains("→") ? real + "→" : "") + "\(from.rawValue)>\(to.rawValue)"
        guard to == .ended, let b = builder else { return }
        b.endCollection(withEnd: date) { [weak self] _, _ in
            guard let self else { return }
            if self.saveOnEnd { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
            self.session = nil; self.builder = nil; self.ending = false
        }
    }
    // MARK: показатели
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let hrStat = workoutBuilder.statistics(for: HKQuantityType(.heartRate))
        let kcalStat = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))
        func v(_ q: HKQuantity?, _ u: HKUnit) -> Int { Int((q?.doubleValue(for: u) ?? 0).rounded()) }
        onVitals?(v(hrStat?.mostRecentQuantity(), bpm), v(hrStat?.averageQuantity(), bpm), v(hrStat?.maximumQuantity(), bpm),
                  v(hrStat?.minimumQuantity(), bpm), v(kcalStat?.sumQuantity(), .kilocalorie()))
    }

    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) { real += tf(" ошибка: %@", error.localizedDescription) }
}
