import HealthKit
import TurnikEngine

/// Основной сеанс HealthKit на часах (WWDC23 10023): часы собирают пульс и калории, iPhone получает зеркало.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var saveOnEnd = false
    /// `end()` уже отправлен сеансу: повторный вызов до подтверждения `.ended` даёт ошибку «Unable to perform end from state Ended».
    private var ending = false
    var onChange: (@Sendable () -> Void)?

    override func start() {
        guard session == nil else { return }
        guard HKHealthStore.isHealthDataAvailable() else { real = "HealthKit недоступен"; return }
        let types: Set<HKSampleType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        store.requestAuthorization(toShare: [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)], read: types) { [weak self] ok, err in
            if !ok { self?.real = "доступ отклонён: \(err?.localizedDescription ?? "-")" }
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
            s.delegate = self
            session = s; builder = b
            let t = Date()
            s.startActivity(with: t)
            real = "запуск auth=\(store.authorizationStatus(for: HKObjectType.workoutType()).rawValue)"
            b.beginCollection(withStart: t) { _, _ in }
            Task { try? await s.startMirroringToCompanionDevice() }
        } catch { real = "не создан: \(error.localizedDescription)" }
    }

    override func end(save: Bool) {
        saveOnEnd = save
        closedWorkout = current()
        guard let s = session else { alive = false; lastEnd = save ? "закрыт с записью" : "закрыт без записи"; return }
        alive = false
        lastEnd = save ? "закрыт с записью" : "закрыт без записи"
        guard !ending, s.state == .running || s.state == .paused else { return }
        ending = true
        s.end()
    }

    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = (real.hasPrefix("запуск") || real.contains("→") ? real + "→" : "") + "\(from.rawValue)>\(to.rawValue)"
        guard to == .ended, let b = builder else { return }
        b.endCollection(withEnd: date) { [weak self] _, _ in
            guard let self else { return }
            if self.saveOnEnd { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
            self.session = nil; self.builder = nil; self.ending = false
        }
    }
    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) { real += " ошибка: \(error.localizedDescription)" }
}
