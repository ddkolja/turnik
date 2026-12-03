import HealthKit
import TurnikEngine

/// Зеркальный сеанс на iPhone: его создают часы; здесь только держим ссылку и закрываем по правилу И-1.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var mirrored: HKWorkoutSession?

    override init() {
        super.init()
        // Регистрировать при каждом запуске (WWDC23 10023): зеркало может прийти в любой момент.
        store.workoutSessionMirroringStartHandler = { [weak self] s in
            s.delegate = self
            self?.mirrored = s
            self?.alive = true; self?.real = tr("зеркало получено")
        }
    }
    override var isAlive: Bool { alive && (mirrored != nil || true) }

    override func end(save: Bool) {
        alive = false; closedWorkout = current()
        lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи")
        mirrored?.end(); mirrored = nil
    }
    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = tf("зеркало: %@", to.rawValue)
        if to == .ended { alive = false; mirrored = nil }
    }
    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) {}
}
